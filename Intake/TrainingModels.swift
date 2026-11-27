import Foundation

/// "Do you want to be bulky or slim?"
nonisolated enum PhysiqueGoal: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case bulky, slim
    var id: String { rawValue }
    var title: String { self == .bulky ? "Bulky & strong" : "Slim & defined" }
    var subtitle: String {
        self == .bulky ? "Build as much muscle and size as possible" : "Lose fat, stay lean, look sharp"
    }
    var symbol: String { self == .bulky ? "dumbbell.fill" : "figure.run" }
    var promptText: String {
        switch self {
        case .bulky: "BULKY: maximise muscle size and strength (hypertrophy focus, calorie surplus)"
        case .slim: "SLIM & DEFINED: lose fat while keeping all muscle (heavy lifting kept, calorie deficit, daily steps, some conditioning)"
        }
    }
}

nonisolated enum TrainingPlace: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case gym, home
    var id: String { rawValue }
    var title: String { self == .gym ? "Gym" : "Home" }
    var promptText: String {
        self == .gym ? "a full commercial gym (barbells, dumbbells, cables, machines)"
                     : "home with bodyweight, a pull-up bar and adjustable dumbbells only"
    }
}

nonisolated struct Exercise: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var sets: Int
    /// e.g. "6-8" or "10-12 each side"
    var reps: String
    var restSeconds: Int
    /// e.g. "1-2 reps left in the tank"
    var effort: String
    var tip: String

    enum CodingKeys: String, CodingKey { case id, name, sets, reps, restSeconds, effort, tip }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Exercise"
        sets = (try? c.decode(Int.self, forKey: .sets)) ?? Int((try? c.decode(Double.self, forKey: .sets)) ?? 3)
        if let r = try? c.decode(String.self, forKey: .reps) { reps = r }
        else if let r = try? c.decode(Int.self, forKey: .reps) { reps = "\(r)" }
        else { reps = "8-12" }
        restSeconds = (try? c.decode(Int.self, forKey: .restSeconds)) ?? Int((try? c.decode(Double.self, forKey: .restSeconds)) ?? 90)
        effort = (try? c.decode(String.self, forKey: .effort)) ?? ""
        tip = (try? c.decode(String.self, forKey: .tip)) ?? ""
    }
}

nonisolated struct WorkoutSession: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    /// Calendar weekday, 1 = Sunday ... 7 = Saturday. Assigned by the app, not the AI.
    var weekday: Int
    var title: String
    var focus: String
    var minutes: Int
    var exercises: [Exercise]
    /// Optional cardio / conditioning finisher.
    var finisher: String?

    enum CodingKeys: String, CodingKey { case id, weekday, title, focus, minutes, exercises, finisher }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        weekday = (try? c.decode(Int.self, forKey: .weekday)) ?? 2
        title = (try? c.decode(String.self, forKey: .title)) ?? "Workout"
        focus = (try? c.decode(String.self, forKey: .focus)) ?? ""
        minutes = (try? c.decode(Int.self, forKey: .minutes)) ?? Int((try? c.decode(Double.self, forKey: .minutes)) ?? 60)
        exercises = (try? c.decode([Exercise].self, forKey: .exercises)) ?? []
        finisher = try? c.decode(String.self, forKey: .finisher)
    }

    var weekdayName: String { Calendar.current.weekdaySymbols[(weekday - 1 + 7) % 7] }
}

nonisolated struct WorkoutProgram: Codable, Hashable, Sendable {
    var createdAt: Date = .now
    var goal: PhysiqueGoal
    var place: TrainingPlace
    var title: String
    var summary: String
    var sessions: [WorkoutSession]
    /// How to add weight / reps week to week.
    var progression: [String]
    /// Steps, sleep, cardio and other non-lifting rules.
    var extras: [String]

    func session(on date: Date) -> WorkoutSession? {
        let wd = Calendar.current.component(.weekday, from: date)
        return sessions.first { $0.weekday == wd }
    }

    /// The next session from today on (today included).
    func nextSession(from date: Date = .now) -> (WorkoutSession, Date)? {
        for offset in 0..<7 {
            guard let d = Calendar.current.date(byAdding: .day, value: offset, to: date),
                  let s = session(on: d) else { continue }
            return (s, d)
        }
        return nil
    }

    /// Training weekdays for n sessions a week, spread for recovery (1 = Sunday).
    static func weekdays(for count: Int) -> [Int] {
        switch count {
        case ...2: [2, 5]                 // Mon, Thu
        case 3: [2, 4, 6]                 // Mon, Wed, Fri
        case 4: [2, 3, 5, 6]              // Mon, Tue, Thu, Fri
        case 5: [2, 3, 4, 6, 7]           // Mon, Tue, Wed, Fri, Sat
        default: [2, 3, 4, 5, 6, 7]       // Mon-Sat
        }
    }
}
