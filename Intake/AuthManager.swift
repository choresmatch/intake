import SwiftUI
import AuthenticationServices
import CryptoKit

/// Sign-in with your own Supabase project (Supabase Auth).
/// - Apple: native Sign in with Apple, then Supabase's id_token grant.
/// - Google: Supabase OAuth with PKCE in ASWebAuthenticationSession.
/// - Before sign-in, a Supabase anonymous session lets scans call the AI function safely.
@Observable
class AuthManager {
    var user: User?
    var isLoading = true
    var isSigningIn = false
    var showError = false
    var errorMessage = ""

    private var webAuthSession: ASWebAuthenticationSession?
    private var appleDelegate: AppleSignInDelegate?
    private var refreshTask: Task<String?, Never>?
    private var retryRefreshAfter = Date.distantPast
    // Goes up on every sign-in and sign-out, so a refresh can tell that the session it asked for is gone.
    private var sessionGeneration = 0
    private let refreshSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()

    struct User: Codable {
        let id: String
        let email: String
        let name: String?
        let picture: String?
    }

    init() {
        Task { await checkAuth() }
    }

    // MARK: Tokens

    /// Reads who a token belongs to. A token that has expired, or will within a minute, gives nil
    /// unless `allowExpired`. Anonymous sessions never count as a signed-in user.
    private func userFromToken(_ token: String, allowExpired: Bool = false) -> User? {
        guard let payload = Self.payload(token), !(payload.is_anonymous ?? false) else { return nil }
        if !allowExpired, let exp = payload.exp, Date(timeIntervalSince1970: exp) < Date().addingTimeInterval(60) {
            return nil
        }
        let meta = payload.user_metadata
        return User(id: payload.sub, email: payload.email ?? "",
                    name: meta?.full_name ?? meta?.name,
                    picture: meta?.avatar_url ?? meta?.picture)
    }

    private struct JWTPayload: Decodable {
        struct Meta: Decodable { let full_name: String?; let name: String?; let avatar_url: String?; let picture: String? }
        let sub: String
        let email: String?
        let exp: TimeInterval?
        let is_anonymous: Bool?
        let user_metadata: Meta?
    }

    private static func payload(_ token: String) -> JWTPayload? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64.append("=") }
        guard let data = Data(base64Encoded: base64) else { return nil }
        return try? JSONDecoder().decode(JWTPayload.self, from: data)
    }

    private static func isFresh(_ token: String) -> Bool {
        guard let exp = payload(token)?.exp else { return false }
        return Date(timeIntervalSince1970: exp) > Date().addingTimeInterval(60)
    }

    @MainActor
    func checkAuth() async {
        defer { isLoading = false }
        if let accessToken = KeychainHelper.get("access_token"), let user = userFromToken(accessToken) {
            self.user = user
            return
        }
        await refreshToken()
    }

    /// A valid access token for the signed-in user, refreshed when needed. Pass `rejected`, the
    /// token the backend just answered 401 for, to force a new one. Nil when signed out.
    @MainActor
    func accessToken(rejected: String? = nil) async -> String? {
        let token: String?
        if let stored = KeychainHelper.get("access_token"), stored != rejected, userFromToken(stored) != nil {
            token = stored
        } else {
            token = await refreshToken()
        }
        if let token, let rejected,
           userFromToken(token)?.id != userFromToken(rejected, allowExpired: true)?.id {
            return nil
        }
        return token
    }

    /// Token for the AI function: the signed-in user's, or an anonymous session before sign-in.
    @MainActor
    func aiToken() async -> String? {
        if user != nil, let token = await accessToken() { return token }
        if let anon = KeychainHelper.get("anon_access_token"), Self.isFresh(anon) { return anon }
        if let refresh = KeychainHelper.get("anon_refresh_token"),
           let session = try? await tokenRequest("refresh_token", body: ["refresh_token": refresh]) {
            storeAnon(session)
            return session.access_token
        }
        // New anonymous session (needs "Allow anonymous sign-ins" on in Supabase).
        guard let session = try? await post("auth/v1/signup", body: [String: String](), as: Session.self) else { return nil }
        storeAnon(session)
        return session.access_token
    }

    private func storeAnon(_ session: Session) {
        KeychainHelper.set("anon_access_token", value: session.access_token)
        KeychainHelper.set("anon_refresh_token", value: session.refresh_token)
    }

    // MARK: Sign in

    @MainActor
    func signIn(provider: String) async {
        guard AppConfig.isConfigured else { setError("Sign-in isn't set up yet."); return }
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            let session: Session
            switch provider {
            case "apple": session = try await signInWithApple()
            default: session = try await signInWithOAuth(provider: provider)
            }
            store(session)
        } catch AuthError.cancelledByUser {
            // User closed the sheet: nothing to show.
        } catch let error as ASAuthorizationError where error.code == .canceled {
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
        } catch {
            setError("Sign in failed: \(Self.describe(error))")
        }
    }

    @MainActor
    private func store(_ session: Session) {
        KeychainHelper.set("access_token", value: session.access_token)
        KeychainHelper.set("refresh_token", value: session.refresh_token)
        sessionGeneration += 1
        refreshTask = nil
        user = userFromToken(session.access_token, allowExpired: true)
    }

    /// Native Sign in with Apple, exchanged for a Supabase session.
    @MainActor
    private func signInWithApple() async throws -> Session {
        let rawNonce = Self.randomString()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(rawNonce)

        let credential: ASAuthorizationAppleIDCredential = try await withCheckedThrowingContinuation { cont in
            let delegate = AppleSignInDelegate(continuation: cont)
            appleDelegate = delegate
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = delegate
            controller.presentationContextProvider = delegate
            controller.performRequests()
        }
        appleDelegate = nil
        guard let tokenData = credential.identityToken, let idToken = String(data: tokenData, encoding: .utf8) else {
            throw AuthError.noCode
        }
        var session = try await tokenRequest("id_token", body: ["provider": "apple", "id_token": idToken, "nonce": rawNonce])

        // Apple shares the name only on the very first sign-in: save it to the account.
        if let name = credential.fullName,
           let full = PersonNameComponentsFormatter().string(from: name).nilIfEmpty {
            if let updated = try? await saveName(full, token: session.access_token) { session = updated }
        }
        return session
    }

    private func saveName(_ name: String, token: String) async throws -> Session? {
        var request = try makeRequest("auth/v1/user", method: "PUT", token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": ["full_name": name]])
        _ = try await URLSession.shared.data(for: request)
        return nil // the next refresh carries the name in the token
    }

    /// Google (or any OAuth provider enabled in Supabase) with PKCE.
    @MainActor
    private func signInWithOAuth(provider: String) async throws -> Session {
        let verifier = Self.randomString()
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        var parts = URLComponents(string: "\(AppConfig.supabaseURL)/auth/v1/authorize")
        parts?.queryItems = [
            URLQueryItem(name: "provider", value: provider),
            URLQueryItem(name: "redirect_to", value: AppConfig.authCallbackURL),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "s256"),
        ]
        guard let url = parts?.url else { throw AuthError.invalidURL }

        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: AppConfig.authCallbackScheme) { url, error in
                if let error { cont.resume(throwing: error) }
                else if let url { cont.resume(returning: url) }
                else { cont.resume(throwing: AuthError.noCode) }
            }
            session.presentationContextProvider = WebAuthPresentationContext.shared
            session.prefersEphemeralWebBrowserSession = false
            webAuthSession = session
            session.start()
        }
        webAuthSession = nil
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw AuthError.noCode
        }
        return try await tokenRequest("pkce", body: ["auth_code": code, "code_verifier": verifier])
    }

    // MARK: Refresh / sign out

    @MainActor
    @discardableResult
    private func refreshToken() async -> String? {
        if let refreshTask { return await refreshTask.value }
        let task = Task { @MainActor in await requestRefresh() }
        refreshTask = task
        let token = await task.value
        if refreshTask == task { refreshTask = nil }
        return token
    }

    @MainActor
    private func requestRefresh() async -> String? {
        guard let stored = KeychainHelper.get("refresh_token") else {
            user = nil
            return nil
        }
        guard Date() >= retryRefreshAfter, AppConfig.isConfigured else { return nil }
        let generation = sessionGeneration
        do {
            let session = try await tokenRequest("refresh_token", body: ["refresh_token": stored], using: refreshSession)
            guard generation == sessionGeneration else { return nil }
            // Supabase rotates refresh tokens: keep the new one.
            KeychainHelper.set("access_token", value: session.access_token)
            KeychainHelper.set("refresh_token", value: session.refresh_token)
            user = userFromToken(session.access_token)
            return session.access_token
        } catch AuthError.serverError(let code) where code == 400 || code == 401 {
            // The session was revoked or expired for good.
            guard generation == sessionGeneration else { return nil }
            await signOut()
            return nil
        } catch {
            // Offline or server trouble: stay signed in as the stored user and retry later.
            guard generation == sessionGeneration else { return nil }
            retryRefreshAfter = Date().addingTimeInterval(30)
            if let access = KeychainHelper.get("access_token") {
                user = userFromToken(access, allowExpired: true)
            }
            return nil
        }
    }

    @MainActor
    func signOut() async {
        sessionGeneration += 1
        refreshTask = nil
        let access = KeychainHelper.get("access_token")
        KeychainHelper.delete("access_token")
        KeychainHelper.delete("refresh_token")
        user = nil
        // End the session on the server too, without waiting for it.
        guard let access, AppConfig.isConfigured, let request = try? makeRequest("auth/v1/logout", method: "POST", token: access) else { return }
        Task { _ = try? await URLSession.shared.data(for: request) }
    }

    // MARK: HTTP

    private struct Session: Decodable {
        let access_token: String
        let refresh_token: String
    }

    private func makeRequest(_ path: String, method: String, token: String? = nil) throws -> URLRequest {
        guard let url = URL(string: "\(AppConfig.supabaseURL)/\(path)") else { throw AuthError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(AppConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        // Publishable keys (sb_publishable_...) go only in "apikey"; send a Bearer token only for a real session.
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private func tokenRequest(_ grant: String, body: [String: String], using urlSession: URLSession = .shared) async throws -> Session {
        try await post("auth/v1/token?grant_type=\(grant)", body: body, as: Session.self, using: urlSession)
    }

    private func post<B: Encodable, T: Decodable>(_ path: String, body: B, as: T.Type, using urlSession: URLSession = .shared) async throws -> T {
        var request = try makeRequest(path, method: "POST")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await urlSession.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard (200..<300).contains(code) else {
            print("[Auth] \(path) -> \(code): \(String(data: data.prefix(400), encoding: .utf8) ?? "")")
            throw AuthError.serverError(statusCode: code)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: Helpers

    private static func randomString() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    private static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func setError(_ message: String) {
        errorMessage = message
        showError = true
    }

    /// Plain wording for network failures; raw URLError text is never shown to the user.
    static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
                return "You're offline. Check your connection and try again."
            case .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .networkConnectionLost:
                return "Couldn't reach the sign-in service. Try again in a moment."
            default:
                return "Something went wrong. Try again."
            }
        }
        return error.localizedDescription
    }
}

private extension String {
    var nilIfEmpty: String? { trimmingCharacters(in: .whitespaces).isEmpty ? nil : self }
}

enum AuthError: LocalizedError {
    case noCode
    case invalidURL
    case serverError(statusCode: Int)
    case popupTimeout
    case cancelledByUser
    case notSignedIn

    var errorDescription: String? {
        switch self {
        case .noCode: return "No sign-in code received"
        case .invalidURL: return "Invalid URL"
        case .serverError(let code): return "Server error (\(code))"
        case .popupTimeout: return "Sign-in timed out — please try again"
        case .cancelledByUser: return "Sign-in cancelled"
        case .notSignedIn: return "Not signed in"
        }
    }
}

// MARK: - Presentation helpers

private func keyWindow() -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.isKeyWindow } ?? ASPresentationAnchor()
}

class WebAuthPresentationContext: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WebAuthPresentationContext()
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { keyWindow() }
}

final class AppleSignInDelegate: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?

    init(continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>) {
        self.continuation = continuation
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation?.resume(returning: credential)
        } else {
            continuation?.resume(throwing: AuthError.noCode)
        }
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { keyWindow() }
}
