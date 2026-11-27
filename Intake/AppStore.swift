import Foundation
import UIKit
import Observation

/// Everything the app saves, in one Codable value. Stored on the device as JSON
/// and, when signed in, mirrored to the cloud as the user's snapshot.
nonisolated struct StoreSnapshot: Codable, Sendable {
    var profile: Profile
    var scans: [ScanRecord]
    var plan: MealPlan?
    var weights: [WeightEntry]
    var habits: Habits?
    var checkIns: [CheckIn]?
    var program: WorkoutProgram?
    /// When this data last changed on any device. Used to decide which copy is newer.
    var updatedAt: Date?

    var isEmpty: Bool {
        !profile.onboarded && scans.isEmpty && weights.isEmpty && plan == nil && program == nil
            && (habits?.isEmpty ?? true) && (checkIns?.isEmpty ?? true)
    }

    var imageFiles: Set<String> { Set(scans.compactMap(\.imageFile)) }
}

@Observable
final class AppStore {
    var profile: Profile { didSet { save() } }
    var scans: [ScanRecord] { didSet { save() } }
    var plan: MealPlan? { didSet { save() } }
    var weights: [WeightEntry] { didSet { save() } }
    var habits: Habits { didSet { save() } }
    var checkIns: [CheckIn] { didSet { save() } }
    var program: WorkoutProgram? { didSet { save() } }
    private(set) var updatedAt: Date
    /// Bumped when photos arrive from the cloud so views showing them refresh.
    private(set) var imageRevision = 0

    /// Called after every local edit, so the sync service can push it.
    @ObservationIgnored var onLocalChange: (() -> Void)?
    @ObservationIgnored private var applyingRemote = false

    private static var folder: URL {
        URL.documentsDirectory.appending(path: "Intake", directoryHint: .isDirectory)
    }
    private static var fileURL: URL { folder.appending(path: "store.json") }

    init() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: Self.fileURL),
           let snap = try? JSONDecoder().decode(StoreSnapshot.self, from: data) {
            profile = snap.profile
            scans = snap.scans
            plan = snap.plan
            weights = snap.weights
            habits = snap.habits ?? Habits()
            checkIns = snap.checkIns ?? []
            program = snap.program
            updatedAt = snap.updatedAt ?? .distantPast
        } else {
            profile = Profile()
            scans = []
            plan = nil
            weights = []
            habits = Habits()
            checkIns = []
            program = nil
            updatedAt = .distantPast
        }
    }

    var snapshot: StoreSnapshot {
        StoreSnapshot(profile: profile, scans: scans, plan: plan,
                      weights: weights.sorted { $0.date < $1.date }, habits: habits,
                      checkIns: checkIns.sorted { $0.date < $1.date }, program: program, updatedAt: updatedAt)
    }

    private func save() {
        guard !applyingRemote else { return }
        updatedAt = .now
        persist()
        onLocalChange?()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    /// Replaces the local data with a copy from the cloud, without triggering a push.
    func apply(_ snap: StoreSnapshot) {
        applyingRemote = true
        profile = snap.profile
        scans = snap.scans
        plan = snap.plan
        weights = snap.weights
        habits = snap.habits ?? Habits()
        checkIns = snap.checkIns ?? []
        program = snap.program
        updatedAt = snap.updatedAt ?? .now
        applyingRemote = false
        persist()
        removeOrphanImages()
    }

    /// Clears this iPhone only (used on sign-out and account deletion). Nothing is pushed.
    func clearLocal() {
        applyingRemote = true
        for file in snapshot.imageFiles {
            try? FileManager.default.removeItem(at: Self.folder.appending(path: file))
        }
        profile = Profile()
        scans = []
        plan = nil
        weights = []
        habits = Habits()
        checkIns = []
        program = nil
        updatedAt = .distantPast
        applyingRemote = false
        persist()
    }

    // MARK: Images

    func saveImage(_ data: Data) -> String {
        let name = "\(UUID().uuidString).jpg"
        try? data.write(to: Self.folder.appending(path: name), options: .atomic)
        return name
    }

    func image(named file: String?) -> UIImage? {
        _ = imageRevision
        guard let file else { return nil }
        return UIImage(contentsOfFile: Self.folder.appending(path: file).path())
    }

    func imageData(named file: String) -> Data? {
        try? Data(contentsOf: Self.folder.appending(path: file))
    }

    func hasImage(named file: String) -> Bool {
        FileManager.default.fileExists(atPath: Self.folder.appending(path: file).path())
    }

    func writeImage(_ data: Data, named file: String) {
        try? data.write(to: Self.folder.appending(path: file), options: .atomic)
        imageRevision += 1
    }

    private func removeOrphanImages() {
        let keep = snapshot.imageFiles
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path())) ?? []
        for file in files where file.hasSuffix(".jpg") && !keep.contains(file) {
            try? FileManager.default.removeItem(at: Self.folder.appending(path: file))
        }
    }

    // MARK: Derived

    var latestFace: ScanRecord? { scans.filter { $0.kind == .face }.max { $0.date < $1.date } }
    var latestBody: ScanRecord? { scans.filter { $0.kind == .body }.max { $0.date < $1.date } }
    var sortedWeights: [WeightEntry] { weights.sorted { $0.date < $1.date } }
    var currentWeight: Double? { sortedWeights.last?.kg }

    var todayMeals: [Meal] {
        guard let plan else { return [] }
        return plan.days[plan.todayIndex].meals
    }

    func toggleMeal(day: Int, mealID: UUID) {
        guard var p = plan,
              let d = p.days.firstIndex(where: { $0.day == day }),
              let m = p.days[d].meals.firstIndex(where: { $0.id == mealID }) else { return }
        p.days[d].meals[m].eaten.toggle()
        plan = p
    }

    func addScan(_ scan: ScanRecord) {
        scans.append(scan)
    }

    func deleteScan(_ scan: ScanRecord) {
        if let file = scan.imageFile {
            try? FileManager.default.removeItem(at: Self.folder.appending(path: file))
        }
        scans.removeAll { $0.id == scan.id }
    }

    func logWeight(_ kg: Double) {
        let cal = Calendar.current
        weights.removeAll { cal.isDateInToday($0.date) }
        weights.append(WeightEntry(kg: kg))
    }

    func eraseAll() {
        for s in scans { deleteScan(s) }
        scans = []
        plan = nil
        weights = []
        habits = Habits()
        checkIns = []
        program = nil
        profile = Profile()
    }

    // MARK: Rituals

    func minutes(for ritual: Ritual) -> Int { habits.times[ritual.id] ?? ritual.defaultMinutes }

    func isEnabled(_ ritual: Ritual) -> Bool { !habits.disabled.contains(ritual.id) }

    /// Enabled rituals that apply on that date, in time order.
    func rituals(on date: Date = .now) -> [Ritual] {
        let periodDay = profile.isPeriodDay(date) ? profile.cycleDay(on: date) : nil
        return RitualCatalog.all
            .filter { isEnabled($0) && $0.applies(on: date) }
            .filter { r in
                if r.periodOnly {
                    guard let day = periodDay else { return false }
                    return day <= (r.periodDayLimit ?? .max)
                }
                // On period days the daily pomegranate replaces the regular one.
                return !(r.id == "pomegranate" && periodDay != nil)
            }
            .sorted { minutes(for: $0) < minutes(for: $1) }
    }

    /// Rituals that count toward the streak (no training-day extras).
    func coreRituals(on date: Date = .now) -> [Ritual] { rituals(on: date).filter { !$0.trainingOnly } }

    func isDone(_ ritual: Ritual, on date: Date = .now) -> Bool {
        habits.done[Habits.key(for: date)]?.contains(ritual.id) ?? false
    }

    func toggle(_ ritual: Ritual, on date: Date = .now) {
        let key = Habits.key(for: date)
        var h = habits
        var list = h.done[key] ?? []
        if let i = list.firstIndex(of: ritual.id) { list.remove(at: i) } else { list.append(ritual.id) }
        h.done[key] = list.isEmpty ? nil : list
        // Keep about four months of history.
        if h.done.count > 120 {
            for old in h.done.keys.sorted().prefix(h.done.count - 120) { h.done[old] = nil }
        }
        habits = h
    }

    // MARK: Water

    static let glassML = 250

    /// Daily goal in glasses: about 35 ml per kg of body weight (8 glasses without a weight), 6-16.
    var waterGoal: Int {
        guard let kg = currentWeight else { return 8 }
        return min(max(Int((kg * 35 / Double(Self.glassML)).rounded()), 6), 16)
    }

    func waterGlasses(on date: Date = .now) -> Int { habits.water[Habits.key(for: date)] ?? 0 }

    func addWater(_ delta: Int, on date: Date = .now) {
        let key = Habits.key(for: date)
        var h = habits
        let value = max(0, min(30, (h.water[key] ?? 0) + delta))
        h.water[key] = value == 0 ? nil : value
        if h.water.count > 120 {
            for old in h.water.keys.sorted().prefix(h.water.count - 120) { h.water[old] = nil }
        }
        habits = h
    }

    // MARK: Day progress

    struct ProgressPart: Identifiable {
        let id: String
        let label: String
        let done: Int
        let total: Int
        var fraction: Double { total == 0 ? 0 : min(1, Double(done) / Double(total)) }
    }

    /// What counts toward today: water always; meals, essentials and workout once the plan is unlocked.
    func dayParts(paid: Bool) -> [ProgressPart] {
        var parts: [ProgressPart] = []
        if paid, !todayMeals.isEmpty {
            parts.append(.init(id: "meals", label: "Meals", done: todayMeals.filter(\.eaten).count, total: todayMeals.count))
        }
        if paid {
            let core = coreRituals()
            if !core.isEmpty {
                parts.append(.init(id: "essentials", label: "Essentials", done: core.filter { isDone($0) }.count, total: core.count))
            }
        }
        parts.append(.init(id: "water", label: "Water", done: waterGlasses(), total: waterGoal))
        if paid, program?.session(on: .now) != nil {
            parts.append(.init(id: "workout", label: "Workout", done: isWorkoutDone() ? 1 : 0, total: 1))
        }
        return parts
    }

    func dayProgress(paid: Bool) -> Double {
        let parts = dayParts(paid: paid)
        guard !parts.isEmpty else { return 0 }
        return parts.map(\.fraction).reduce(0, +) / Double(parts.count)
    }

    /// Share (0-1) of core rituals done on that day.
    func ritualProgress(on date: Date = .now) -> Double {
        let core = coreRituals(on: date)
        guard !core.isEmpty else { return 0 }
        return Double(core.filter { isDone($0, on: date) }.count) / Double(core.count)
    }

    /// A day counts once at least 60% of its core rituals are done.
    static let streakThreshold = 0.6

    /// Consecutive counted days, ending today (or yesterday while today is still in progress).
    var streak: Int {
        let cal = Calendar.current
        var day = cal.startOfDay(for: .now)
        if ritualProgress(on: day) < Self.streakThreshold {
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        while ritualProgress(on: day) >= Self.streakThreshold, count < 400 {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    /// Average ritual completion over the last `days` days, as a whole percent.
    func ritualAdherence(days: Int = 7) -> Int {
        let cal = Calendar.current
        let values = (0..<days).compactMap { cal.date(byAdding: .day, value: -$0, to: .now) }.map { ritualProgress(on: $0) }
        guard !values.isEmpty else { return 0 }
        return Int((values.reduce(0, +) / Double(values.count) * 100).rounded())
    }

    // MARK: Weekly rhythm

    var latestScan: ScanRecord? { scans.max { $0.date < $1.date } }

    /// Each kind of scan can be taken once every 30 days. Monthly gaps make the
    /// before/after comparison meaningful and stop people chasing daily noise.
    static let scanIntervalDays = 30

    func lastScan(_ kind: ScanKind) -> ScanRecord? { kind == .face ? latestFace : latestBody }

    /// When this kind of scan unlocks again; nil means it can be taken now.
    func nextScanAllowed(_ kind: ScanKind) -> Date? {
        guard let last = lastScan(kind),
              let next = Calendar.current.date(byAdding: .day, value: Self.scanIntervalDays,
                                               to: Calendar.current.startOfDay(for: last.date)),
              next > .now else { return nil }
        return next
    }

    func canScan(_ kind: ScanKind) -> Bool { nextScanAllowed(kind) == nil }

    /// The next monthly scan is due 30 days after the last one.
    var nextScanDue: Date? {
        guard let last = latestScan else { return nil }
        return Calendar.current.date(byAdding: .day, value: Self.scanIntervalDays, to: Calendar.current.startOfDay(for: last.date))
    }

    var scanIsDue: Bool { nextScanDue.map { $0 <= .now } ?? false }

    var daysSinceLastScan: Int {
        guard let last = latestScan else { return 0 }
        return Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: last.date),
                                               to: Calendar.current.startOfDay(for: .now)).day ?? 0
    }

    /// The check-in opens on the plan's 7th day, until one is done for this plan.
    var checkInDue: Bool {
        guard let plan else { return false }
        let age = Calendar.current.dateComponents([.day], from: plan.startDay, to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return age >= 6 && !checkIns.contains { $0.date >= plan.createdAt }
    }

    var checkInDueDate: Date? {
        guard let plan else { return nil }
        return Calendar.current.date(byAdding: .day, value: 6, to: plan.startDay)
    }

    // MARK: Workouts

    static let workoutDoneID = "workout"

    func isWorkoutDone(on date: Date = .now) -> Bool {
        habits.done[Habits.key(for: date)]?.contains(Self.workoutDoneID) ?? false
    }

    func toggleWorkout(on date: Date = .now) {
        let key = Habits.key(for: date)
        var h = habits
        var list = h.done[key] ?? []
        if let i = list.firstIndex(of: Self.workoutDoneID) { list.remove(at: i) } else { list.append(Self.workoutDoneID) }
        h.done[key] = list.isEmpty ? nil : list
        habits = h
    }

    /// Workouts done in the last 28 days.
    var workoutsLast28Days: Int {
        (0..<28).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) }
            .filter { isWorkoutDone(on: $0) }.count
    }

    func replaceMeal(day: Int, mealID: UUID, with meal: Meal) {
        guard var p = plan,
              let d = p.days.firstIndex(where: { $0.day == day }),
              let m = p.days[d].meals.firstIndex(where: { $0.id == mealID }) else { return }
        p.days[d].meals[m] = meal
        plan = p
    }
}
