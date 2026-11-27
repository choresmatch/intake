import Foundation

nonisolated enum ScanKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case face, body
    var id: String { rawValue }

    var title: String { self == .face ? "Face scan" : "Body scan" }
}

nonisolated enum BodyGoal: String, Codable, Sendable, CaseIterable, Identifiable {
    case lose, maintain, gain
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lose: "Lose weight"
        case .maintain: "Stay & tone"
        case .gain: "Gain weight"
        }
    }
    var short: String {
        switch self {
        case .lose: "lose"
        case .maintain: "maintain"
        case .gain: "gain"
        }
    }
}

nonisolated struct Finding: Codable, Hashable, Sendable, Identifiable {
    var id: String { title }
    var title: String
    var advice: String
    var icon: String?
}

nonisolated struct FoodPick: Codable, Hashable, Sendable, Identifiable {
    var id: String { name }
    var name: String
    var icon: String?
    var why: String?
}

/// One colour in a personal palette.
nonisolated struct ColorSwatch: Codable, Hashable, Sendable, Identifiable {
    var id: String { hex + name }
    var name: String
    /// "#RRGGBB"
    var hex: String
    var use: String?
}

/// Colours that suit the face in a face scan: skin undertone, hair, eyes and contrast.
nonisolated struct FacePalette: Codable, Hashable, Sendable {
    var season: String
    var undertone: String
    var summary: String
    var best: [ColorSwatch]
    var avoid: [ColorSwatch]
}

nonisolated struct ScanRecord: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    var date: Date = .now
    var kind: ScanKind
    var imageFile: String?
    var score: Int
    var headline: String
    var findings: [Finding]
    var foods: [FoodPick]
    var avoid: [String] = []
    // Body scan extras
    var bodyType: String?
    var dailyCalories: Int?
    var proteinGrams: Int?
    var goal: BodyGoal?
    /// Body scans: estimated body-fat percentage (midpoint of the AI's range).
    var bodyFatPercent: Int?
    /// Face scans: severity 0-100 per concern (0 = none), e.g. "redness": 40. Used for before/after proof.
    var metrics: [String: Int]?
    /// Face scans: the colours that flatter this face. nil on older scans.
    var palette: FacePalette?
}

nonisolated struct Meal: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    var slot: String
    var name: String
    var detail: String
    var calories: Int
    var benefit: String
    var eaten: Bool = false

    enum CodingKeys: String, CodingKey { case id, slot, name, detail, calories, benefit, eaten }

    init(slot: String, name: String, detail: String, calories: Int, benefit: String) {
        self.slot = slot; self.name = name; self.detail = detail; self.calories = calories; self.benefit = benefit
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        slot = (try? c.decode(String.self, forKey: .slot)) ?? "Meal"
        name = (try? c.decode(String.self, forKey: .name)) ?? "Meal"
        detail = (try? c.decode(String.self, forKey: .detail)) ?? ""
        calories = (try? c.decode(Int.self, forKey: .calories)) ?? Int((try? c.decode(Double.self, forKey: .calories)) ?? 0)
        benefit = (try? c.decode(String.self, forKey: .benefit)) ?? ""
        eaten = (try? c.decode(Bool.self, forKey: .eaten)) ?? false
    }
}

nonisolated struct DayPlan: Codable, Hashable, Sendable, Identifiable {
    var id: Int { day }
    var day: Int
    var meals: [Meal]
    /// One small, high-impact addition for the day (amount + why).
    var booster: String?
}

nonisolated struct MealPlan: Codable, Hashable, Sendable {
    var createdAt: Date = .now
    var title: String
    var focus: String
    var dailyCalories: Int?
    var days: [DayPlan]
    var sourceScan: ScanKind?
    /// What the AI changed when it adapted the plan after a weekly check-in.
    var changes: [String]?
    /// 1 for the first plan, +1 for every adapted week.
    var week: Int?

    var startDay: Date { Calendar.current.startOfDay(for: createdAt) }

    /// Index of today's day in the plan (0-based), clamped to the last day.
    var todayIndex: Int {
        let diff = Calendar.current.dateComponents([.day], from: startDay, to: Calendar.current.startOfDay(for: .now)).day ?? 0
        return max(0, min(days.count - 1, diff))
    }

    var adherence: Double {
        let upTo = days.prefix(todayIndex + 1).flatMap(\.meals)
        guard !upTo.isEmpty else { return 0 }
        return Double(upTo.filter(\.eaten).count) / Double(upTo.count)
    }
}

/// The weekly "how did it go" answers that the AI uses to adapt next week's plan.
nonisolated struct CheckIn: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    var date: Date = .now
    /// 1-5 scales.
    var energy: Int
    var sleep: Int
    var digestion: Int
    var skin: Int
    /// 1 = still hungry, 3 = just right, 5 = too full.
    var fullness: Int
    var hardestMeal: String?
    var note: String = ""
    var mealAdherence: Int?
    var ritualAdherence: Int?

    var promptText: String {
        var parts = [
            "energy \(energy)/5", "sleep \(sleep)/5", "digestion \(digestion)/5 (1 = very bloated, 5 = calm)",
            "skin feels \(skin)/5 (1 = worse, 5 = clearer)",
            "fullness \(fullness)/5 (1 = still hungry, 3 = just right, 5 = too full)",
        ]
        if let hardestMeal, !hardestMeal.isEmpty { parts.append("hardest meal to stick to: \(hardestMeal)") }
        if let mealAdherence { parts.append("ate \(mealAdherence)% of planned meals") }
        if let ritualAdherence { parts.append("did \(ritualAdherence)% of the daily essentials") }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append("their note: \"\(trimmed.prefix(400))\"") }
        return parts.joined(separator: ", ")
    }
}

/// Daily-ritual progress and settings. Every field decodes leniently so older saves still load.
nonisolated struct Habits: Codable, Hashable, Sendable {
    /// Day key ("yyyy-MM-dd") -> ids of rituals done that day.
    var done: [String: [String]] = [:]
    /// Rituals the user switched off.
    var disabled: [String] = []
    /// Custom reminder times, minutes after midnight, by ritual id.
    var times: [String: Int] = [:]
    var remindersOn: Bool = false
    /// Day key -> glasses of water (250 ml) logged that day.
    var water: [String: Int] = [:]
    var waterRemindersOn: Bool = false

    init() {}

    enum CodingKeys: String, CodingKey { case done, disabled, times, remindersOn, water, waterRemindersOn }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        done = (try? c.decodeIfPresent([String: [String]].self, forKey: .done)) ?? [:]
        disabled = (try? c.decodeIfPresent([String].self, forKey: .disabled)) ?? []
        times = (try? c.decodeIfPresent([String: Int].self, forKey: .times)) ?? [:]
        remindersOn = (try? c.decodeIfPresent(Bool.self, forKey: .remindersOn)) ?? false
        water = (try? c.decodeIfPresent([String: Int].self, forKey: .water)) ?? [:]
        waterRemindersOn = (try? c.decodeIfPresent(Bool.self, forKey: .waterRemindersOn)) ?? false
    }

    var isEmpty: Bool { done.isEmpty && disabled.isEmpty && times.isEmpty && water.isEmpty }

    static func key(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

nonisolated struct WeightEntry: Codable, Hashable, Sendable, Identifiable {
    var id: UUID = UUID()
    var date: Date = .now
    var kg: Double
}

nonisolated struct Profile: Codable, Hashable, Sendable {
    var name: String = ""
    var heightCm: Double?
    var goal: BodyGoal = .lose
    var targetChangeKg: Double = 5
    var aiConsent: Bool = false
    var onboarded: Bool = false

    // "About you" questionnaire, asked once after the first sign-in. All optional so older
    // saved profiles still decode.
    var age: Int?
    var gender: Gender?
    var workout: WorkoutFrequency?
    /// 0-10 self-ratings.
    var dietSatisfaction: Int?
    var healthSatisfaction: Int?
    var looksSatisfaction: Int?
    /// Things the user flagged as problems, e.g. "Snoring". nil when nothing was picked.
    var issues: [String]?
    // Training answers (body scan setup / training setup).
    var physique: PhysiqueGoal?
    var trainingDays: Int?
    var trainingPlace: TrainingPlace?
    /// Workout reminder time, minutes after midnight.
    var workoutMinutes: Int?
    // Period tracker. Start dates the user logged (most recent last), and lengths in days.
    var periodStarts: [Date]?
    var cycleLength: Int?
    var periodLength: Int?
    /// Set when the questionnaire is finished (or skipped); nil means it has not been shown yet.
    var aboutCompletedAt: Date?

    /// One line of facts for the AI prompts; empty when nothing was answered.
    // MARK: Cycle

    var tracksCycle: Bool { !(periodStarts ?? []).isEmpty }
    var lastPeriodStart: Date? { periodStarts?.max() }
    var periodDays: Int { min(max(periodLength ?? 5, 2), 10) }

    /// Set length, else the average of the logged cycles, else 28.
    var cycleDays: Int {
        if let cycleLength { return min(max(cycleLength, 21), 45) }
        let starts = (periodStarts ?? []).sorted()
        let gaps = zip(starts, starts.dropFirst()).compactMap { a, b in
            Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: a),
                                            to: Calendar.current.startOfDay(for: b)).day
        }.filter { (21...45).contains($0) }
        guard !gaps.isEmpty else { return 28 }
        return Int((Double(gaps.reduce(0, +)) / Double(gaps.count)).rounded())
    }

    /// Day of the cycle (1 = first period day), predicted forward from the last logged start.
    func cycleDay(on date: Date) -> Int? {
        guard let last = lastPeriodStart else { return nil }
        let cal = Calendar.current
        guard let days = cal.dateComponents([.day], from: cal.startOfDay(for: last), to: cal.startOfDay(for: date)).day,
              days >= 0 else { return nil }
        return days % cycleDays + 1
    }

    func isPeriodDay(_ date: Date) -> Bool { (cycleDay(on: date) ?? .max) <= periodDays }

    func cyclePhase(on date: Date) -> CyclePhase? {
        guard let day = cycleDay(on: date) else { return nil }
        let ovulation = cycleDays - 14
        if day <= periodDays { return .period }
        if day < ovulation - 1 { return .follicular }
        if day <= ovulation + 1 { return .ovulation }
        return .luteal
    }

    /// Predicted start of the next period after today.
    var nextPeriodStart: Date? {
        guard let day = cycleDay(on: .now) else { return nil }
        return Calendar.current.date(byAdding: .day, value: cycleDays - day + 1, to: Calendar.current.startOfDay(for: .now))
    }

    /// For the AI: where they are in the cycle, so period days get the right foods.
    var cycleSummary: String {
        guard let day = cycleDay(on: .now), let phase = cyclePhase(on: .now) else { return "" }
        var text = "tracks her cycle: \(cycleDays)-day cycle, period lasts about \(periodDays) days, today is cycle day \(day) (\(phase.title.lowercased()))"
        if phase == .period {
            text += "; her period continues for about \(periodDays - day + 1) more day(s) from today (plan day 1)"
        } else if let next = nextPeriodStart,
                  let inDays = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: next).day,
                  inDays < 7 {
            text += "; her next period is expected on plan day \(inDays + 1)"
        }
        return text + ". On period days follow the cycle rules in the notes"
    }

    var aboutSummary: String {
        var parts: [String] = []
        if let age { parts.append("Age \(age)") }
        if let gender, gender != .unspecified { parts.append(gender.title.lowercased()) }
        if let workout { parts.append("works out \(workout.promptText)") }
        if let dietSatisfaction { parts.append("diet satisfaction \(dietSatisfaction)/10") }
        if let healthSatisfaction { parts.append("health satisfaction \(healthSatisfaction)/10") }
        if let looksSatisfaction { parts.append("satisfaction with looks \(looksSatisfaction)/10") }
        if let issues, !issues.isEmpty { parts.append("wants their plan to address: \(issues.joined(separator: ", "))") }
        if let physique { parts.append("wants to look \(physique == .bulky ? "bulky and strong (muscle gain, calorie surplus)" : "slim and defined (fat loss, keep muscle)")") }
        if !cycleSummary.isEmpty { parts.append(cycleSummary) }
        if let trainingDays { parts.append("lifts \(trainingDays) days a week at \(trainingPlace == .home ? "home" : "the gym")") }
        return parts.joined(separator: ", ")
    }
}

nonisolated enum Gender: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case female, male, unspecified
    var id: String { rawValue }
    var title: String {
        switch self {
        case .female: "Woman"
        case .male: "Man"
        case .unspecified: "Prefer not to say"
        }
    }
    var symbol: String {
        switch self {
        case .female: "figure.stand.dress"
        case .male: "figure.stand"
        case .unspecified: "circle.dashed"
        }
    }
}

nonisolated enum WorkoutFrequency: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case never, light, regular, athlete
    var id: String { rawValue }
    var title: String {
        switch self {
        case .never: "Not really"
        case .light: "1–2 times a week"
        case .regular: "3–4 times a week"
        case .athlete: "5+ times a week"
        }
    }
    var subtitle: String {
        switch self {
        case .never: "Mostly walking and daily life"
        case .light: "A class or a run here and there"
        case .regular: "Training is part of my week"
        case .athlete: "I train almost every day"
        }
    }
    var symbol: String {
        switch self {
        case .never: "figure.walk"
        case .light: "figure.yoga"
        case .regular: "figure.run"
        case .athlete: "figure.strengthtraining.traditional"
        }
    }
    var promptText: String {
        switch self {
        case .never: "rarely (sedentary)"
        case .light: "1-2 times a week"
        case .regular: "3-4 times a week"
        case .athlete: "5+ times a week (very active)"
        }
    }
}
