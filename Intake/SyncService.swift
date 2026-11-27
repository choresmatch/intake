import Foundation
import Observation

/// Keeps the on-device store and the user's cloud copy (your Supabase project) in step.
/// The device copy is always written first; the cloud follows when signed in and online.
@Observable
final class SyncService {
    enum Status: Equatable {
        case idle
        case syncing
        case synced(Date)
        case failed(String)
    }

    private(set) var status: Status = .idle
    private(set) var isWorking = false

    private let store: AppStore
    let auth: AuthManager

    @ObservationIgnored private var pushTask: Task<Void, Never>?
    @ObservationIgnored private var isPushing = false
    @ObservationIgnored private var pushAgain = false

    private let bucket = "scan-photos"
    private var baseURL: String { AppConfig.supabaseURL }
    private var anonKey: String { AppConfig.supabaseAnonKey }

    init(store: AppStore, auth: AuthManager) {
        self.store = store
        self.auth = auth
        store.onLocalChange = { [weak self] in self?.schedulePush() }
    }

    var isConfigured: Bool { !baseURL.isEmpty && !anonKey.isEmpty }

    // MARK: Public actions

    /// Sign in, then merge whatever is on this iPhone with what is already in the account.
    func signIn(provider: String) async {
        await auth.signIn(provider: provider)
        guard auth.user != nil else { return }
        await reconcileAfterSignIn()
    }

    /// Called on launch and whenever the app comes back to the foreground.
    func refresh() async {
        await waitForAuth()
        guard auth.user != nil, isConfigured else { return }
        await run {
            let remote = try await self.fetchRemote()
            let local = self.store.snapshot
            guard let remote else {
                if !local.isEmpty { try await self.pushNow() }
                return
            }
            let remoteDate = remote.updatedAt ?? .distantPast
            if remoteDate.timeIntervalSince(local.updatedAt ?? .distantPast) > 1 {
                self.store.apply(remote)
                try await self.downloadMissingImages()
            } else if (local.updatedAt ?? .distantPast).timeIntervalSince(remoteDate) > 1 {
                try await self.pushNow()
            } else {
                try await self.downloadMissingImages()
            }
        }
    }

    func syncNow() async {
        await run { try await self.pushNow() }
    }

    /// Uploads anything pending, then signs out and clears this iPhone.
    /// Returns false (and stays signed in) when the latest changes could not be saved.
    func signOut() async -> Bool {
        pushTask?.cancel()
        if auth.user != nil, isConfigured {
            let ok = await run { try await self.pushNow() }
            guard ok else { return false }
        }
        await auth.signOut()
        store.clearLocal()
        status = .idle
        return true
    }

    /// Deletes the account's cloud data (snapshot and every photo), then signs out and clears this iPhone.
    func deleteAccount() async -> Bool {
        pushTask?.cancel()
        guard let userID = auth.user?.id else { return false }
        let ok = await run {
            let files = try await self.listRemoteFiles(userID: userID)
            if !files.isEmpty {
                try await self.deleteRemoteFiles(files.map { "\(userID)/\($0)" })
            }
            _ = try await self.send("rest/v1/user_snapshots?user_id=eq.\(userID)", method: "DELETE",
                                    expect: [200, 204])
            // Removes the sign-in account itself (App Store rule 5.1.1(v)).
            _ = try await self.send("functions/v1/delete-account", method: "POST", body: Data("{}".utf8),
                                    headers: ["Content-Type": "application/json"], expect: [200, 204])
        }
        guard ok else { return false }
        UserDefaults.standard.removeObject(forKey: uploadedKey(userID))
        await auth.signOut()
        store.clearLocal()
        status = .idle
        return true
    }

    // MARK: Flow

    private func reconcileAfterSignIn() async {
        guard isConfigured else { return }
        await run {
            let local = self.store.snapshot
            if let remote = try await self.fetchRemote() {
                let merged = Self.merge(local: local, remote: remote)
                self.store.apply(merged)
                try await self.downloadMissingImages()
                if !local.isEmpty { try await self.pushNow() }
            } else if !local.isEmpty {
                try await self.pushNow()
            }
        }
    }

    private func schedulePush() {
        guard auth.user != nil, isConfigured else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            await self.run { try await self.pushNow() }
        }
    }

    /// Runs one sync step, tracking status. Returns whether it succeeded.
    @discardableResult
    private func run(_ work: @escaping () async throws -> Void) async -> Bool {
        isWorking = true
        status = .syncing
        defer { isWorking = false }
        do {
            try await work()
            status = .synced(.now)
            return true
        } catch {
            print("Sync failed: \(error)")
            status = .failed(Self.describe(error))
            return false
        }
    }

    /// Uploads new photos, removes deleted ones, then saves the snapshot. Serialised.
    private func pushNow() async throws {
        if isPushing { pushAgain = true; return }
        isPushing = true
        defer { isPushing = false }
        repeat {
            pushAgain = false
            try await pushOnce()
        } while pushAgain
    }

    private func pushOnce() async throws {
        guard let userID = auth.user?.id else { throw AuthError.notSignedIn }
        let snap = store.snapshot
        var uploaded = Set(UserDefaults.standard.stringArray(forKey: uploadedKey(userID)) ?? [])

        for file in snap.imageFiles.subtracting(uploaded) {
            guard let data = store.imageData(named: file) else { continue }
            _ = try await send("storage/v1/object/\(bucket)/\(userID)/\(file)", method: "POST", body: data,
                               headers: ["Content-Type": "image/jpeg", "x-upsert": "true"], expect: [200, 201])
            uploaded.insert(file)
            UserDefaults.standard.set(Array(uploaded), forKey: uploadedKey(userID))
        }

        let removed = uploaded.subtracting(snap.imageFiles)
        if !removed.isEmpty {
            try await deleteRemoteFiles(removed.map { "\(userID)/\($0)" })
            uploaded.subtract(removed)
            UserDefaults.standard.set(Array(uploaded), forKey: uploadedKey(userID))
        }

        let row = SnapshotRow(user_id: userID, data: snap,
                              updated_at: ISO8601DateFormatter().string(from: snap.updatedAt ?? .now))
        _ = try await send("rest/v1/user_snapshots", method: "POST", body: try JSONEncoder().encode(row),
                           headers: ["Content-Type": "application/json",
                                     "Prefer": "resolution=merge-duplicates,return=minimal"],
                           expect: [200, 201, 204])
    }

    /// Whether this account has paid for the 7-day plan. Only the payment webhook writes this table.
    func fetchAccess() async throws -> Bool {
        guard let userID = auth.user?.id else { return false }
        let id = userID.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? userID
        let data = try await send("rest/v1/entitlements?select=active&user_id=eq.\(id)", expect: [200])
        return try JSONDecoder().decode([AccessRow].self, from: data).first?.active ?? false
    }

    private struct AccessRow: Decodable { let active: Bool }

    /// A Stripe page where the user can cancel or change their subscription.
    func billingPortalURL() async throws -> URL? {
        struct Reply: Decodable { let url: String }
        let data = try await send("functions/v1/billing-portal", method: "POST", body: Data("{}".utf8),
                                  headers: ["Content-Type": "application/json"], expect: [200])
        return URL(string: try JSONDecoder().decode(Reply.self, from: data).url)
    }

    private func fetchRemote() async throws -> StoreSnapshot? {
        let data = try await send("rest/v1/user_snapshots?select=data", expect: [200])
        let rows = try JSONDecoder().decode([SnapshotData].self, from: data)
        return rows.first?.data
    }

    private func downloadMissingImages() async throws {
        guard let userID = auth.user?.id else { return }
        // What the cloud already holds; photos only on this iPhone get uploaded by the next push.
        let uploaded = Set(try await listRemoteFiles(userID: userID))
        UserDefaults.standard.set(Array(uploaded), forKey: uploadedKey(userID))
        for file in store.snapshot.imageFiles where !store.hasImage(named: file) {
            guard uploaded.contains(file) else { continue }
            let data = try await send("storage/v1/object/authenticated/\(bucket)/\(userID)/\(file)", expect: [200])
            store.writeImage(data, named: file)
        }
        let localOnly = store.snapshot.imageFiles.subtracting(uploaded).filter { store.hasImage(named: $0) }
        if !localOnly.isEmpty { try await pushNow() }
    }

    private func listRemoteFiles(userID: String) async throws -> [String] {
        let body = try JSONEncoder().encode(ListRequest(prefix: userID, limit: 1000, offset: 0))
        let data = try await send("storage/v1/object/list/\(bucket)", method: "POST", body: body,
                                  headers: ["Content-Type": "application/json"], expect: [200])
        return try JSONDecoder().decode([ListedObject].self, from: data)
            .map(\.name)
            .filter { $0.hasSuffix(".jpg") }
    }

    private func deleteRemoteFiles(_ paths: [String]) async throws {
        let body = try JSONEncoder().encode(DeleteRequest(prefixes: paths))
        _ = try await send("storage/v1/object/\(bucket)", method: "DELETE", body: body,
                           headers: ["Content-Type": "application/json"], expect: [200])
    }

    private func waitForAuth() async {
        var waited = 0
        while auth.isLoading && waited < 100 {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 1
        }
    }

    private func uploadedKey(_ userID: String) -> String { "sync.uploaded.\(userID)" }

    // MARK: HTTP

    /// One authenticated request to Supabase. A 401 for a token that looked valid is retried once with a fresh one.
    private func send(_ path: String, method: String = "GET", body: Data? = nil,
                      headers: [String: String] = [:], expect: Set<Int>) async throws -> Data {
        guard let token = await auth.accessToken() else { throw AuthError.notSignedIn }
        var (data, code) = try await raw(path, method: method, body: body, headers: headers, token: token)
        if code == 401 || code == 403, let renewed = await auth.accessToken(rejected: token) {
            (data, code) = try await raw(path, method: method, body: body, headers: headers, token: renewed)
        }
        guard expect.contains(code) else {
            let message = String(data: data, encoding: .utf8) ?? ""
            print("Supabase \(method) \(path) -> \(code): \(message)")
            throw AuthError.serverError(statusCode: code)
        }
        return data
    }

    private func raw(_ path: String, method: String, body: Data?, headers: [String: String],
                     token: String) async throws -> (Data, Int) {
        guard let url = URL(string: "\(baseURL)/\(path)") else { throw AuthError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 30
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? -1)
    }

    private static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError {
            return urlError.code == .notConnectedToInternet ? "You're offline" : "Couldn't reach the cloud"
        }
        if let authError = error as? AuthError, case .notSignedIn = authError { return "Signed out" }
        return "Couldn't sync"
    }

    // MARK: Merge

    /// Combines this iPhone's data with the account's on first sign-in, so nothing is lost:
    /// scans and weigh-ins from both are kept, the newer profile and plan win.
    static func merge(local: StoreSnapshot, remote: StoreSnapshot) -> StoreSnapshot {
        if local.isEmpty { return remote }
        if remote.isEmpty { return local }
        let localNewer = (local.updatedAt ?? .distantPast) >= (remote.updatedAt ?? .distantPast)

        let profile: Profile
        if local.profile.onboarded != remote.profile.onboarded {
            profile = local.profile.onboarded ? local.profile : remote.profile
        } else {
            profile = localNewer ? local.profile : remote.profile
        }

        var scans: [UUID: ScanRecord] = [:]
        for scan in (localNewer ? remote.scans + local.scans : local.scans + remote.scans) { scans[scan.id] = scan }

        let cal = Calendar.current
        var byDay: [Date: WeightEntry] = [:]
        for entry in local.weights + remote.weights {
            let day = cal.startOfDay(for: entry.date)
            if let existing = byDay[day], existing.date >= entry.date { continue }
            byDay[day] = entry
        }

        let plan: MealPlan?
        switch (local.plan, remote.plan) {
        case let (l?, r?): plan = l.createdAt >= r.createdAt ? l : r
        case let (l, r): plan = l ?? r
        }

        // Ritual check-offs from both devices are kept; settings come from the newer copy.
        var habits = (localNewer ? local.habits : remote.habits) ?? local.habits ?? remote.habits ?? Habits()
        for (day, ids) in (local.habits?.done ?? [:]).merging(remote.habits?.done ?? [:], uniquingKeysWith: { a, b in Array(Set(a + b)) }) {
            habits.done[day] = ids
        }

        let program: WorkoutProgram?
        switch (local.program, remote.program) {
        case let (l?, r?): program = l.createdAt >= r.createdAt ? l : r
        case let (l, r): program = l ?? r
        }

        var checkIns: [UUID: CheckIn] = [:]
        for c in (local.checkIns ?? []) + (remote.checkIns ?? []) { checkIns[c.id] = c }

        return StoreSnapshot(profile: profile,
                             scans: scans.values.sorted { $0.date < $1.date },
                             plan: plan,
                             weights: byDay.values.sorted { $0.date < $1.date },
                             habits: habits,
                             checkIns: checkIns.values.sorted { $0.date < $1.date },
                             program: program,
                             updatedAt: .now)
    }
}

// MARK: - Wire types

private nonisolated struct SnapshotRow: Encodable, Sendable {
    let user_id: String
    let data: StoreSnapshot
    let updated_at: String
}

private nonisolated struct SnapshotData: Decodable, Sendable {
    let data: StoreSnapshot
}

private nonisolated struct ListRequest: Encodable, Sendable {
    let prefix: String
    let limit: Int
    let offset: Int
}

private nonisolated struct ListedObject: Decodable, Sendable {
    let name: String
}

private nonisolated struct DeleteRequest: Encodable, Sendable {
    let prefixes: [String]
}
