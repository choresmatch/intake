import Foundation
import UIKit
import ImageIO

nonisolated enum AIError: LocalizedError {
    case notConfigured, auth, balance, rateLimited, server(Int), badResponse, imageTooLarge, noConsent, retake(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "AI isn't available in this build yet. Please try again later."
        case .auth: "AI features are currently unavailable. Please restart the app."
        case .balance: "AI features are temporarily unavailable. Please try again later."
        case .rateLimited: "Too many requests. Wait a moment and try again."
        case .server: "Something went wrong on our side. Please try again."
        case .badResponse: "The analysis came back incomplete. Please try another scan."
        case .imageTooLarge: "That photo is too large to analyse. Please try again."
        case .noConsent: "Allow AI analysis first to scan."
        case .retake(let why): "Retake the photo: \(why) This one didn't count toward your monthly scan."
        }
    }
}

/// Talks to your Supabase "ai" function, which calls OpenRouter. Primary model is Gemini Flash; Claude Sonnet and GPT-5 mini are fallbacks.
nonisolated struct AIService: Sendable {
    static let models = ["google/gemini-3.8-flash", "anthropic/claude-sonnet-5.5", "openai/gpt-5-mini"]

    static let disclaimer = "General nutrition guidance, not medical advice. See a doctor or dermatologist for persistent skin or weight concerns."

    // MARK: Public API

    static func analyzeFace(jpeg: Data, about: String = "", previous: ScanRecord? = nil) async throws -> ScanRecord {
        let prompt = """
        You are a nutrition-focused skin analyst for a diet app whose philosophy is "you are what you eat".
        \(KnowledgeLibrary.block())
        \(about.isEmpty ? "" : "About the user: \(about).")
        \(previousBlock(previous))
        STEP 1 - photo quality. Set "usable" to false if ANY of these is true: no face or more than one face; face not facing the camera; strongly backlit, very dark or blurry; heavy filter, beauty mode or heavy makeup; hair, glasses or hands covering much of the skin. Then put a short fix in "retake" (max 12 words, e.g. "Face a window, remove glasses, no filter.") and keep the other fields minimal.
        STEP 2 - if usable, examine forehead, cheeks, nose, chin, under-eyes and jawline separately before scoring. Identify only concerns you can actually see (acne, dryness, redness, oiliness, dullness, dark circles, uneven tone). Do not guess at what is not visible, and allow for the photo's lighting and white balance.
        Score with this fixed rubric: 90-100 clear, even, hydrated; 75-89 minor issues; 60-74 several visible issues; 40-59 widespread issues; below 40 severe.
        For each concern, give diet-based advice only (foods to add or reduce). Be kind, concise, non-medical.
        Respond with ONLY valid JSON, no markdown, in this exact shape:
        {"usable": <true or false>, "retake": "<fix, only when usable is false>",
         "score": <0-100 integer skin health score>,
         "headline": "<one short sentence summary>",
         "findings": [{"title": "<e.g. Mild acne>", "advice": "<max 6 words, e.g. cut sugar and dairy>", "icon": "<one SF Symbol name: sparkles, drop, flame, sun.max, moon.zzz, circle.dotted, humidity>"}],
         "foods": [{"name": "<single food>", "icon": "<one SF Symbol: fish, leaf, carrot, tree, drop.fill, cup.and.saucer, takeoutbag.and.cup.and.straw, birthday.cake, circle.grid.cross>", "why": "<max 8 words>"}],
         "avoid": ["<food to reduce>"],
         "metrics": {"acne": <0-100>, "redness": <0-100>, "dryness": <0-100>, "oiliness": <0-100>, "dark circles": <0-100>, "dullness": <0-100>},
         "palette": {"season": "<colour season, e.g. Soft Autumn, Cool Summer, Bright Winter, Warm Spring>",
                     "undertone": "<Warm, Cool or Neutral>",
                     "summary": "<max 20 words: why these colours suit them, naming skin undertone, hair, eyes and contrast>",
                     "best": [{"name": "<colour name>", "hex": "#RRGGBB", "use": "<max 4 words, e.g. tops near the face>"}],
                     "avoid": [{"name": "<colour name>", "hex": "#RRGGBB", "use": "<max 6 words why>"}]}}
        Metrics are visible severity, 0 = none, 100 = severe. Be consistent so monthly re-scans can be compared fairly.
        Return 2-4 findings, exactly 4 foods, 2-4 avoid items, and all 6 metrics.
        For the palette, judge the skin undertone (veins, how skin reacts to warm vs cool light), natural hair and eye colour, and the contrast between them. Allow for the photo's lighting. Give exactly 8 best colours and 3 to avoid, as real #RRGGBB hex values that match the colour names.
        """
        let raw = try await complete(prompt: prompt, imageJPEG: jpeg, maxTokens: 4000, temperature: 0.1)
        let parsed: FaceJSON = try decode(raw)
        if parsed.usable == false {
            throw AIError.retake(parsed.retake ?? "Face a window in daylight, no filter or glasses.")
        }
        return ScanRecord(
            kind: .face,
            score: max(0, min(100, parsed.score)),
            headline: parsed.headline,
            findings: parsed.findings,
            foods: parsed.foods,
            avoid: parsed.avoid ?? [],
            metrics: parsed.metrics,
            palette: parsed.palette
        )
    }

    static func analyzeBody(jpeg: Data, weightKg: Double?, heightCm: Double?, goal: BodyGoal, changeKg: Double, about: String = "",
                            age: Int? = nil, gender: Gender? = nil, workout: WorkoutFrequency? = nil,
                            physique: PhysiqueGoal? = nil, previous: ScanRecord? = nil) async throws -> ScanRecord {
        var facts = "Goal: \(goal.short) weight"
        if !about.isEmpty { facts += ". \(about)" }
        if goal != .maintain { facts += " by about \(Int(changeKg)) kg" }
        if let weightKg { facts += ". Current weight: \(String(format: "%.1f", weightKg)) kg" }
        if let heightCm { facts += ". Height: \(Int(heightCm)) cm" }
        if let physique { facts += ". Wants to look: \(physique.promptText)" }
        let maintenance = maintenanceCalories(weightKg: weightKg, heightCm: heightCm, age: age, gender: gender, workout: workout)
        if let maintenance {
            facts += ". Calculated maintenance (Mifflin-St Jeor x activity): \(maintenance) kcal/day. Base dailyCalories on it: lose = 15-20% below, maintain = same, gain = 250-400 above (bulky goal: about 10% above)"
        }
        let prompt = """
        You are a supportive nutrition coach for a diet app whose philosophy is "you are what you eat".
        \(KnowledgeLibrary.block())
        \(previousBlock(previous))
        STEP 1 - photo quality. Set "usable" to false if no single full body is visible head to feet, the person is in very baggy clothes, the photo is very dark or blurry, or the pose hides the shape (sitting, twisted). Put a short fix in "retake" (max 12 words, e.g. "Stand straight, full body in frame, fitted clothes.").
        STEP 2 - if usable, look at shoulders, arms, chest, waist, hips and legs, and estimate body-fat percentage from visible definition (abs, obliques, arm vascularity, waist shape) using the user's sex and age. Estimate the general body type and composition in neutral, kind language (never shaming).
        User facts: \(facts).
        Recommend a safe daily calorie target and protein target for the goal (never below 1200 kcal; gaining should be a modest surplus).
        Protein: 1.6-2.2 g per kg of body weight (use the top end when losing fat or building muscle).
        Respond with ONLY valid JSON, no markdown, in this exact shape:
        {"usable": <true or false>, "retake": "<fix, only when usable is false>",
         "bodyFatPercent": <integer estimate>,
         "score": <0-100 overall fitness/balance score>,
         "headline": "<one short encouraging sentence>",
         "bodyType": "<e.g. Lean, Average build, Athletic, Soft build>",
         "dailyCalories": <integer>,
         "proteinGrams": <integer>,
         "findings": [{"title": "<e.g. Calorie target>", "advice": "<max 6 words>", "icon": "<one SF Symbol: flame, bolt, figure.walk, drop, scalemass, fork.knife, moon.zzz>"}],
         "foods": [{"name": "<single food>", "icon": "<one SF Symbol: fish, leaf, carrot, tree, drop.fill, cup.and.saucer, takeoutbag.and.cup.and.straw, circle.grid.cross>", "why": "<max 8 words>"}],
         "avoid": ["<food to reduce>"]}
        Return 3 findings, exactly 4 foods, 2-4 avoid items.
        """
        let raw = try await complete(prompt: prompt, imageJPEG: jpeg, maxTokens: 4000, temperature: 0.1)
        let parsed: BodyJSON = try decode(raw)
        if parsed.usable == false {
            throw AIError.retake(parsed.retake ?? "Stand straight, full body in frame, fitted clothes.")
        }
        // Keep the targets inside safe, evidence-based ranges whatever the model says.
        var calories = parsed.dailyCalories
        if let maintenance, let c = calories {
            calories = min(max(c, Int(Double(maintenance) * 0.75)), Int(Double(maintenance) * 1.2))
        }
        if let c = calories { calories = max(c, 1200) }
        var protein = parsed.proteinGrams
        if let weightKg, let p = protein {
            protein = min(max(p, Int(weightKg * 1.4)), Int(weightKg * 2.4))
        }
        return ScanRecord(
            kind: .body,
            score: max(0, min(100, parsed.score)),
            headline: parsed.headline,
            findings: parsed.findings,
            foods: parsed.foods,
            avoid: parsed.avoid ?? [],
            bodyType: parsed.bodyType,
            dailyCalories: calories,
            proteinGrams: protein,
            goal: goal,
            bodyFatPercent: parsed.bodyFatPercent.map { max(3, min(60, $0)) }
        )
    }

    /// Next week's plan: keeps what worked, fixes what didn't, based on the weekly check-in.
    static func adaptPlan(previous: MealPlan, checkIn: CheckIn, earlier: [CheckIn], face: ScanRecord?, body: ScanRecord?,
                          goal: BodyGoal, about: String = "") async throws -> MealPlan {
        var lastWeek: [String] = []
        for day in previous.days {
            let meals = day.meals.map { "\($0.slot): \($0.name) (\($0.calories) kcal, \($0.eaten ? "eaten" : "skipped"))" }
            lastWeek.append("Day \(day.day): " + meals.joined(separator: "; "))
        }
        var context = planContext(face: face, body: body, goal: goal, about: about)
        context.append("Last week's plan \"\(previous.title)\" (\(previous.dailyCalories ?? 0) kcal/day):\n" + lastWeek.joined(separator: "\n"))
        context.append("This week's check-in: \(checkIn.promptText).")
        if !earlier.isEmpty {
            context.append("Earlier check-ins (oldest first): " + earlier.suffix(3).map(\.promptText).joined(separator: " | "))
        }
        let prompt = """
        You are adapting a weekly meal plan for a diet app ("you are what you eat").
        \(KnowledgeLibrary.block())
        \(context.joined(separator: "\n"))
        Build NEXT week's 7-day plan. Keep meals they ate and liked (eaten), replace meals they skipped, and respond to the check-in:
        low energy -> steadier carbs and protein earlier in the day; bloating -> gentler fibre, fewer raw crucifers, more cooked foods; poor sleep -> lighter dinners, magnesium-rich foods;
        still hungry -> more volume and protein within the calorie target; too full -> smaller portions; skin worse -> lean harder on the skin foods; hardest meal -> make that slot simpler and quicker.
        Follow the nutrition notes above when present. Each day has exactly 4 meals with slots "Breakfast", "Lunch", "Snack", "Dinner".
        Respond with ONLY valid JSON, no markdown:
        {"title": "<short plan name, max 4 words>",
         "focus": "<one sentence on what this week targets>",
         "dailyCalories": <integer>,
         "changes": ["<what you changed and why, max 10 words, speak to the user as 'you'>"],
         "days": [{"day": 1, "booster": "<the day's booster from the notes: exact amount + why, max 22 words>", "meals": [{"slot": "Breakfast", "name": "<dish, max 5 words>", "detail": "<ingredients with grams or spoons, then protein grams, max 22 words>", "calories": <integer>, "benefit": "<why it helps, max 6 words>"}]}]}
        Give 2-4 changes. Include days 1 through 7.
        """
        let raw = try await complete(prompt: prompt, imageJPEG: nil, maxTokens: 12000)
        let parsed = try decode(raw, as: PlanJSON.self)
        var plan = parsed.asPlan
        guard !plan.days.isEmpty else { throw AIError.badResponse }
        plan.changes = parsed.changes
        plan.week = (previous.week ?? 1) + 1
        plan.sourceScan = previous.sourceScan
        return plan
    }

    /// A single replacement meal for the same slot, close in calories.
    static func swapMeal(_ meal: Meal, reason: String, plan: MealPlan, dayMeals: [Meal], face: ScanRecord?, body: ScanRecord?,
                         goal: BodyGoal, about: String = "") async throws -> Meal {
        let context = planContext(face: face, body: body, goal: goal, about: about)
        let others = dayMeals.filter { $0.id != meal.id }.map { "\($0.slot): \($0.name)" }.joined(separator: "; ")
        let prompt = """
        Suggest ONE replacement meal for a diet app ("you are what you eat").
        \(KnowledgeLibrary.block())
        \(context.joined(separator: "\n"))
        Plan focus: \(plan.focus)
        Replace this \(meal.slot.lowercased()): "\(meal.name)" (\(meal.detail), \(meal.calories) kcal).
        The user wants: \(reason). Other meals that day: \(others).
        Same slot, whole foods, within 10% of \(meal.calories) kcal, clearly different from the original and the other meals.
        Respond with ONLY valid JSON, no markdown:
        {"slot": "\(meal.slot)", "name": "<dish, max 5 words>", "detail": "<ingredients, max 12 words>", "calories": <integer>, "benefit": "<why it helps, max 6 words>"}
        """
        let raw = try await complete(prompt: prompt, imageJPEG: nil, maxTokens: 1500)
        var swapped: Meal = try decode(raw)
        guard !swapped.name.isEmpty, swapped.name != "Meal" else { throw AIError.badResponse }
        swapped.slot = meal.slot
        return swapped
    }

    private static func planContext(face: ScanRecord?, body: ScanRecord?, goal: BodyGoal, about: String) -> [String] {
        var context: [String] = []
        if !about.isEmpty {
            context.append("About the user: \(about). Match portions to their activity, and lean on whichever of diet, health or looks they rate lowest.")
        }
        if let face {
            context.append("Skin scan: score \(face.score). Concerns: " + face.findings.map { "\($0.title) (\($0.advice))" }.joined(separator: "; ") + ". Favour: " + face.foods.map(\.name).joined(separator: ", ") + ". Reduce: " + face.avoid.joined(separator: ", ") + ".")
        }
        if let body {
            context.append("Body scan: \(body.bodyType ?? "unknown build"), goal \(goal.short) weight, target \(body.dailyCalories ?? 2000) kcal/day, \(body.proteinGrams ?? 100) g protein. Favour: " + body.foods.map(\.name).joined(separator: ", ") + ".")
        }
        if context.isEmpty { context.append("General healthy eating, goal \(goal.short) weight.") }
        return context
    }

    static func buildPlan(face: ScanRecord?, body: ScanRecord?, goal: BodyGoal, about: String = "") async throws -> MealPlan {
        var context: [String] = []
        if !about.isEmpty {
            context.append("About the user: \(about). Match portions to their activity, and lean on whichever of diet, health or looks they rate lowest.")
        }
        if let face {
            context.append("Skin scan: score \(face.score). Concerns: " + face.findings.map { "\($0.title) (\($0.advice))" }.joined(separator: "; ") + ". Favour: " + face.foods.map(\.name).joined(separator: ", ") + ". Reduce: " + face.avoid.joined(separator: ", ") + ".")
        }
        if let body {
            context.append("Body scan: \(body.bodyType ?? "unknown build"), goal \(goal.short) weight, target \(body.dailyCalories ?? 2000) kcal/day, \(body.proteinGrams ?? 100) g protein. Favour: " + body.foods.map(\.name).joined(separator: ", ") + ".")
        }
        if context.isEmpty { context.append("General healthy eating, goal \(goal.short) weight.") }

        let prompt = """
        Create a simple, realistic 7-day meal plan for a diet app ("you are what you eat").
        \(KnowledgeLibrary.block())
        \(context.joined(separator: "\n"))
        Follow the nutrition notes above strictly: build each day around the founder's daily protocol, and give each day one different booster. Use real, tasty dishes from whole foods that are easy to find. Hit the calorie and protein targets: aim for 25-40 g protein per main meal. Each day has exactly 4 meals with slots "Breakfast", "Lunch", "Snack", "Dinner". Vary the meals across days.
        Respond with ONLY valid JSON, no markdown:
        {"title": "<short plan name, max 4 words>",
         "focus": "<one sentence on what the plan targets>",
         "dailyCalories": <integer>,
         "days": [{"day": 1, "booster": "<the day's booster from the notes: exact amount + why, max 22 words>", "meals": [{"slot": "Breakfast", "name": "<dish, max 5 words>", "detail": "<ingredients with grams or spoons, then protein grams, max 22 words>", "calories": <integer>, "benefit": "<why it helps, max 6 words>"}]}]}
        Include days 1 through 7.
        """
        let raw = try await complete(prompt: prompt, imageJPEG: nil, maxTokens: 12000)
        var plan: MealPlan = try decode(raw, as: PlanJSON.self).asPlan
        plan.sourceScan = face != nil && body == nil ? .face : (body != nil && face == nil ? .body : nil)
        guard !plan.days.isEmpty else { throw AIError.badResponse }
        return plan
    }

    /// A full weekly gym program for "bulky" or "slim", following Knowledge/training.md.
    static func buildProgram(profile: Profile, body: ScanRecord?, weightKg: Double?) async throws -> WorkoutProgram {
        let goal = profile.physique ?? .slim
        let place = profile.trainingPlace ?? .gym
        let weekdays = WorkoutProgram.weekdays(for: profile.trainingDays ?? 4)
        let dayNames = weekdays.map { Calendar.current.weekdaySymbols[$0 - 1] }
        var facts = ["Goal: \(goal.promptText)", "Trains at \(place.promptText)",
                     "\(weekdays.count) sessions a week, on \(dayNames.joined(separator: ", "))"]
        if !profile.aboutSummary.isEmpty { facts.append("About them: \(profile.aboutSummary)") }
        if let weightKg { facts.append("Weight \(String(format: "%.1f", weightKg)) kg") }
        if let h = profile.heightCm { facts.append("Height \(Int(h)) cm") }
        if let body {
            var line = "Body scan: \(body.bodyType ?? "unknown build")"
            if let bf = body.bodyFatPercent { line += ", about \(bf)% body fat" }
            line += ". Notes: " + body.findings.map { "\($0.title) (\($0.advice))" }.joined(separator: "; ")
            facts.append(line)
        }
        let prompt = """
        You are an elite strength and physique coach. Build the most effective weekly program possible for this person, strictly following the training rules in the notes.
        \(KnowledgeLibrary.block())
        \(facts.joined(separator: ".\n")).
        Use only equipment available at their training place. Use exact, common exercise names. Make sure weekly hard sets per muscle group match the rules for their goal, and every muscle is trained at least twice a week.
        Respond with ONLY valid JSON, no markdown:
        {"title": "<program name, max 4 words>",
         "summary": "<2 sentences: why this split and how it gets their goal>",
         "sessions": [{"title": "<e.g. Upper A>", "focus": "<max 8 words>", "minutes": <integer>,
                       "exercises": [{"name": "<exercise>", "sets": <integer>, "reps": "<e.g. 6-8>", "restSeconds": <integer>,
                                      "effort": "<e.g. 1-2 reps left in the tank>", "tip": "<one form cue, max 12 words>"}],
                       "finisher": "<optional conditioning finisher, or empty string>"}],
         "progression": ["<3-4 short rules for adding weight and reps, and the deload week>"],
         "extras": ["<3-5 short rules: steps, cardio, sleep, protein in grams per day for their weight, pre/post-workout food>"]}
        Return exactly \(weekdays.count) sessions, in training order.
        """
        let raw = try await complete(prompt: prompt, imageJPEG: nil, maxTokens: 8000, temperature: 0.3)
        let parsed: ProgramJSON = try decode(raw)
        var sessions = parsed.sessions.filter { !$0.exercises.isEmpty }
        guard !sessions.isEmpty else { throw AIError.badResponse }
        for i in sessions.indices {
            sessions[i].weekday = weekdays[i % weekdays.count]
            if sessions[i].finisher?.trimmingCharacters(in: .whitespaces).isEmpty ?? false { sessions[i].finisher = nil }
        }
        // Keep the first session per weekday only (in case the model returned extra).
        var seen = Set<Int>()
        sessions = sessions.filter { seen.insert($0.weekday).inserted }
        return WorkoutProgram(goal: goal, place: place, title: parsed.title, summary: parsed.summary,
                              sessions: sessions, progression: parsed.progression, extras: parsed.extras)
    }

    private struct ProgramJSON: Decodable {
        var title: String; var summary: String; var sessions: [WorkoutSession]
        var progression: [String]; var extras: [String]
        enum K: String, CodingKey { case title, summary, sessions, progression, extras }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            title = (try? c.decode(String.self, forKey: .title)) ?? "Your program"
            summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
            sessions = (try? c.decode([WorkoutSession].self, forKey: .sessions)) ?? []
            progression = (try? c.decode([String].self, forKey: .progression)) ?? []
            extras = (try? c.decode([String].self, forKey: .extras)) ?? []
        }
    }

    // MARK: Accuracy helpers

    /// Tells the model what it said last time so month-to-month numbers stay comparable.
    static func previousBlock(_ previous: ScanRecord?) -> String {
        guard let previous else { return "" }
        let days = Calendar.current.dateComponents([.day], from: previous.date, to: .now).day ?? 0
        var line = "This user's previous scan, \(days) days ago: score \(previous.score)"
        if let m = previous.metrics, !m.isEmpty {
            line += ", metrics " + m.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        }
        if let bf = previous.bodyFatPercent { line += ", body fat about \(bf)%" }
        return line + ". Use the same rubric. Only move a number when the change is clearly visible; otherwise keep it close."
    }

    /// Mifflin-St Jeor resting energy x activity factor; nil without weight and height.
    static func maintenanceCalories(weightKg: Double?, heightCm: Double?, age: Int?, gender: Gender?, workout: WorkoutFrequency?) -> Int? {
        guard let w = weightKg, let h = heightCm else { return nil }
        let a = Double(age ?? 30)
        let sexTerm: Double = switch gender {
        case .male?: 5
        case .female?: -161
        default: -78
        }
        let bmr = 10 * w + 6.25 * h - 5 * a + sexTerm
        let factor: Double = switch workout {
        case .never?: 1.2
        case .light?: 1.375
        case .regular?: 1.55
        case .athlete?: 1.725
        case nil: 1.375
        }
        return Int((bmr * factor).rounded())
    }

    // MARK: Plumbing

    /// Accepts 72, 72.5 or "72" — models are not always strict about number types.
    private struct FlexInt: Decodable {
        let value: Int?
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let i = try? c.decode(Int.self) { value = i }
            else if let d = try? c.decode(Double.self) { value = Int(d.rounded()) }
            else if let s = try? c.decode(String.self) {
                value = Int(s.filter { $0.isNumber || $0 == "." }.split(separator: ".").first ?? "")
            } else { value = nil }
        }
    }

    private struct FaceJSON: Decodable {
        var score: Int; var headline: String; var findings: [Finding]; var foods: [FoodPick]; var avoid: [String]?
        var metrics: [String: Int]?
        var palette: FacePalette?
        var usable: Bool?; var retake: String?
        enum K: String, CodingKey { case score, headline, findings, foods, avoid, metrics, palette, usable, retake }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            score = (try? c.decode(FlexInt.self, forKey: .score))?.value ?? 70
            headline = (try? c.decode(String.self, forKey: .headline)) ?? "Here is what your skin shows"
            findings = (try? c.decode([Finding].self, forKey: .findings)) ?? []
            foods = (try? c.decode([FoodPick].self, forKey: .foods)) ?? []
            avoid = try? c.decode([String].self, forKey: .avoid)
            if let raw = try? c.decode([String: FlexInt].self, forKey: .metrics) {
                let clean = raw.compactMapValues { $0.value.map { max(0, min(100, $0)) } }
                metrics = clean.isEmpty ? nil : clean
            }
            if var p = try? c.decode(FacePalette.self, forKey: .palette) {
                p.best = p.best.filter { HexColor.parse($0.hex) != nil }
                p.avoid = p.avoid.filter { HexColor.parse($0.hex) != nil }
                palette = p.best.isEmpty ? nil : p
            }
            usable = try? c.decode(Bool.self, forKey: .usable)
            retake = try? c.decode(String.self, forKey: .retake)
            guard usable == false || !findings.isEmpty || !foods.isEmpty else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No findings or foods"))
            }
        }
    }
    private struct BodyJSON: Decodable {
        var score: Int; var headline: String; var bodyType: String?; var dailyCalories: Int?; var proteinGrams: Int?
        var findings: [Finding]; var foods: [FoodPick]; var avoid: [String]?
        var usable: Bool?; var retake: String?; var bodyFatPercent: Int?
        enum K: String, CodingKey { case score, headline, bodyType, dailyCalories, proteinGrams, findings, foods, avoid, usable, retake, bodyFatPercent }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: K.self)
            score = (try? c.decode(FlexInt.self, forKey: .score))?.value ?? 70
            headline = (try? c.decode(String.self, forKey: .headline)) ?? "Here is your body plan"
            bodyType = try? c.decode(String.self, forKey: .bodyType)
            dailyCalories = (try? c.decode(FlexInt.self, forKey: .dailyCalories))?.value
            proteinGrams = (try? c.decode(FlexInt.self, forKey: .proteinGrams))?.value
            findings = (try? c.decode([Finding].self, forKey: .findings)) ?? []
            foods = (try? c.decode([FoodPick].self, forKey: .foods)) ?? []
            avoid = try? c.decode([String].self, forKey: .avoid)
            usable = try? c.decode(Bool.self, forKey: .usable)
            retake = try? c.decode(String.self, forKey: .retake)
            bodyFatPercent = (try? c.decode(FlexInt.self, forKey: .bodyFatPercent))?.value
            guard usable == false || !findings.isEmpty || !foods.isEmpty else {
                throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "No findings or foods"))
            }
        }
    }
    private struct PlanJSON: Decodable {
        var title: String; var focus: String; var dailyCalories: Int?; var days: [DayPlan]
        var changes: [String]?
        var asPlan: MealPlan {
            MealPlan(title: title, focus: focus, dailyCalories: dailyCalories,
                     days: days.sorted { $0.day < $1.day }.filter { !$0.meals.isEmpty })
        }
    }

    private static func decode<T: Decodable>(_ raw: String, as: T.Type = T.self) throws -> T {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
            text = String(text[start...end])
        }
        guard let data = text.data(using: .utf8) else { throw AIError.badResponse }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            print("[AI] decode \(T.self) failed: \(error)\nraw: \(raw.prefix(1500))")
            throw AIError.badResponse
        }
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
            let finish_reason: String?
        }
        let choices: [Choice]
    }

    private static func complete(prompt: String, imageJPEG: Data?, maxTokens: Int, temperature: Double = 0.4) async throws -> String {
        // The AI key never ships in the app: requests go through your Supabase "ai" function.
        guard AppConfig.isConfigured, let url = URL(string: "\(AppConfig.supabaseURL)/functions/v1/ai") else {
            throw AIError.notConfigured
        }
        guard let key = await AIAuth.token() else { throw AIError.auth }

        var content: [[String: Any]] = [["type": "text", "text": prompt]]
        if let imageJPEG {
            content.append(["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(imageJPEG.base64EncodedString())"]])
        }
        let body: [String: Any] = [
            "model": models[0],
            "messages": [["role": "user", "content": content]],
            "max_tokens": maxTokens,
            "temperature": temperature,
            "response_format": ["type": "json_object"]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(AppConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        var lastError: Error = AIError.badResponse
        for attempt in 0..<3 {
            if attempt > 0 { try await Task.sleep(for: .seconds(Double(attempt) * 1.5)) }
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if !(200..<300).contains(status) {
                    print("[AI] HTTP \(status): \(String(data: data.prefix(600), encoding: .utf8) ?? "")")
                }
                switch status {
                case 200..<300:
                    guard let decoded = try? JSONDecoder().decode(ChatResponse.self, from: data) else {
                        print("[AI] unreadable reply: \(String(data: data.prefix(600), encoding: .utf8) ?? "")")
                        throw AIError.badResponse
                    }
                    let choice = decoded.choices.first
                    print("[AI] reply finish=\(choice?.finish_reason ?? "nil") chars=\(choice?.message.content?.count ?? 0)")
                    guard let text = choice?.message.content, !text.isEmpty else { throw AIError.badResponse }
                    return text
                case 401, 403: throw AIError.auth
                case 402: throw AIError.balance
                case 413: throw AIError.imageTooLarge
                case 429: lastError = AIError.rateLimited
                default: lastError = AIError.server(status)
                }
            } catch let error as AIError {
                switch error {
                case .rateLimited, .server, .badResponse: lastError = error
                default: throw error
                }
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: Image prep

    /// Re-encodes a photo against a byte budget so it fits the gateway's request limit.
    static func prepareJPEG(_ data: Data, budget: Int = 2_500_000) throws -> Data {
        let ladder: [(CGFloat, CGFloat)] = [(1280, 0.82), (1024, 0.78), (832, 0.74), (640, 0.70), (512, 0.65)]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw AIError.imageTooLarge }
        for (edge, quality) in ladder {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: edge
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: quality) else { continue }
            if jpeg.count <= budget { return jpeg }
        }
        throw AIError.imageTooLarge
    }
}

/// Supplies the token the AI function needs (set at launch from AuthManager).
enum AIAuth {
    static var provider: (() async -> String?)?
    static func token() async -> String? { await provider?() }
}
