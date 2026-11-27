import Foundation

nonisolated enum RitualPart: String, CaseIterable, Identifiable, Sendable {
    case morning, day, night
    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: "Morning"
        case .day: "Day"
        case .night: "Night"
        }
    }
    var symbol: String {
        switch self {
        case .morning: "sunrise"
        case .day: "sun.max"
        case .night: "moon.stars"
        }
    }
    /// The part of the day the clock is in right now.
    static var current: RitualPart {
        let hour = Calendar.current.component(.hour, from: .now)
        return hour < 11 ? .morning : (hour < 19 ? .day : .night)
    }
}

/// One step of the daily protocol, with the reasons it matters.
nonisolated struct Ritual: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let amount: String
    let icon: String
    let part: RitualPart
    /// Default reminder time, minutes after midnight.
    let defaultMinutes: Int
    /// Calendar weekdays (1 = Sunday) it applies to; nil means every day.
    var weekdays: Set<Int>? = nil
    /// Training-day items: shown, but not counted for the streak and never reminded.
    var trainingOnly: Bool = false
    /// Only on period days; with a limit, only on the first N days of the period.
    var periodOnly: Bool = false
    var periodDayLimit: Int? = nil
    let why: String
    let facts: [String]

    func applies(on date: Date) -> Bool {
        guard let weekdays else { return true }
        return weekdays.contains(Calendar.current.component(.weekday, from: date))
    }

    /// Sardines and eggs alternate day by day.
    func title(on date: Date) -> String {
        guard id == "protein_breakfast" else { return title }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return day.isMultiple(of: 2) ? "Sardines in olive oil" : "Eggs"
    }

    static func timeText(_ minutes: Int) -> String {
        var c = DateComponents()
        c.hour = minutes / 60
        c.minute = minutes % 60
        let date = Calendar.current.date(from: c) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

nonisolated enum RitualCatalog {
    static let all: [Ritual] = [
        Ritual(id: "evoo_morning", title: "Olive oil on waking",
               amount: "1 tbsp extra virgin olive oil, empty stomach. Some days add 1 tsp cod liver oil or 5 mg astaxanthin to the same spoon.",
               icon: "drop.fill", part: .morning, defaultMinutes: 7 * 60,
               why: "Extra virgin olive oil is 'good calories'. Unlike refined seed oils and processed fats, it arrives with polyphenols, vitamin E and oleic acid intact, so your body gets protection along with the energy.",
               facts: [
                   "Its polyphenol oleocanthal acts on the same inflammation pathway as ibuprofen, which is the peppery tickle in the back of your throat.",
                   "Oleic acid helps keep cell membranes, including skin cells, supple.",
                   "Taken first thing, the fat slows the rise in blood sugar from your next meal and keeps you full longer.",
                   "Fat-soluble nutrients (vitamins A, D, E, K, astaxanthin) need fat to be absorbed, which is why they share this spoon.",
               ]),
        Ritual(id: "blueberry_water", title: "Blueberry mineral water",
               amount: "A glass of water with freeze-dried wild blueberry powder, 5 Biosil drops and a pinch of Baja Gold salt. Some days 1/4 tsp pearl powder.",
               icon: "waterbottle", part: .morning, defaultMinutes: 7 * 60 + 5,
               why: "You wake up slightly dehydrated. This glass rehydrates with real minerals, while wild blueberries bring some of the densest anthocyanins of any food.",
               facts: [
                   "Wild blueberries carry roughly twice the antioxidants of cultivated ones.",
                   "Biosil provides silicon, which the body uses to build collagen for skin, hair and nails.",
                   "Unrefined sea salt adds trace minerals and helps the water actually stay in your cells.",
               ]),
        Ritual(id: "pumpkin_seeds", title: "Raw pumpkin seeds",
               amount: "1 tbsp, unroasted and unsalted, right after the olive oil.",
               icon: "leaf", part: .morning, defaultMinutes: 7 * 60 + 10,
               why: "Pumpkin seeds are one of the richest whole-food sources of zinc and magnesium, two minerals most people run low on.",
               facts: [
                   "Zinc supports skin repair and helps calm breakouts.",
                   "Magnesium helps with steady energy and deeper sleep.",
                   "Raw seeds keep their delicate fats. Roasting damages them.",
               ]),
        Ritual(id: "chia", title: "Overnight chia",
               amount: "Chia seeds soaked overnight, eaten with pumpkin seeds.",
               icon: "circle.grid.cross", part: .morning, defaultMinutes: 7 * 60 + 30,
               why: "Soaked chia turns into a gel that feeds your gut bacteria and keeps you full for hours.",
               facts: [
                   "2 tbsp give about 10 g of fibre, a third of a day's target.",
                   "Chia is one of the best plant sources of omega-3 (ALA).",
                   "Soaking makes the seeds easier to digest. Set tomorrow's jar tonight.",
               ]),
        Ritual(id: "protein_breakfast", title: "Sardines or eggs",
               amount: "Alternate: sardines soaked in olive oil one morning, eggs the next.",
               icon: "fish", part: .morning, defaultMinutes: 8 * 60,
               why: "A real protein breakfast steadies your appetite for the whole day. Alternating gives you the best of both.",
               facts: [
                   "Sardines bring omega-3s (EPA and DHA), vitamin D and calcium from their soft bones.",
                   "Eggs bring choline for the brain, plus lutein for the eyes and skin.",
                   "Small fish sit low on the food chain, so they carry very little mercury.",
               ]),
        Ritual(id: "pomegranate", title: "Pomegranate",
               amount: "One pomegranate, 3 times a week.",
               icon: "heart.circle", part: .day, defaultMinutes: 13 * 60,
               weekdays: [2, 4, 6],
               why: "Pomegranate's punicalagins are among the strongest antioxidants found in food.",
               facts: [
                   "Gut bacteria turn its compounds into urolithin A, which is linked to renewing the cell's energy factories.",
                   "Linked in studies to healthier blood pressure and blood flow.",
               ]),
        Ritual(id: "pre_workout", title: "Before training",
               amount: "A banana, or 3 dates.",
               icon: "bolt", part: .day, defaultMinutes: 17 * 60,
               trainingOnly: true,
               why: "Fast, whole-food carbohydrate tops up your energy so you train harder without crashing.",
               facts: ["Potassium in both helps prevent cramps.", "Eat 30 to 60 minutes before you start."]),
        Ritual(id: "post_workout", title: "After training",
               amount: "A pomegranate, or completely natural coconut water (no additives, no added sugar).",
               icon: "drop", part: .day, defaultMinutes: 18 * 60 + 30,
               trainingOnly: true,
               why: "This replaces the fluids and minerals you sweated out and starts recovery.",
               facts: ["Coconut water is naturally rich in potassium, a real electrolyte drink.", "Check the label: only coconut water, nothing added."]),
        Ritual(id: "humming", title: "Hum for 28 minutes",
               amount: "28 minutes in total. Split it up however you like: walking, cooking, in the shower.",
               icon: "waveform", part: .day, defaultMinutes: 18 * 60,
               why: "Humming is the simplest nervous-system reset there is. It's free, silent to others and surprisingly powerful.",
               facts: [
                   "Humming raised nitric oxide in the nose about 15-fold compared with quiet breathing (Karolinska Institute study). Nitric oxide helps open the airways and defend against germs.",
                   "The vibration stimulates the vagus nerve, shifting the body into calm 'rest and digest' mode, which helps digestion too.",
                   "It slows the out-breath, which lowers stress and can ease snoring by toning the throat.",
               ]),
        Ritual(id: "period_steak", title: "Steak for your period",
               amount: "150-200 g steak (grass-fed if you can), on the first 3 days of your period. Add peppers or a kiwi for vitamin C.",
               icon: "fork.knife", part: .day, defaultMinutes: 13 * 60 + 15,
               periodOnly: true, periodDayLimit: 3,
               why: "Every period costs you iron, and low iron feels like tiredness, low mood and brain fog. Red meat brings heme iron, the form your body absorbs best, plus B12 and zinc.",
               facts: [
                   "Iron from meat is absorbed far better than iron from plants.",
                   "Vitamin C in the same meal helps you absorb even more of it.",
                   "Women who have heavy periods are the group most often low in iron.",
               ]),
        Ritual(id: "period_pomegranate", title: "Pomegranate, every period day",
               amount: "One pomegranate a day while your period lasts.",
               icon: "heart.circle", part: .day, defaultMinutes: 16 * 60,
               periodOnly: true,
               why: "Pomegranate is one of the richest foods in anti-inflammatory polyphenols, and a sweet whole-food answer to period cravings.",
               facts: [
                   "Its punicalagins are among the strongest antioxidants measured in food.",
                   "It replaces the usual 3-times-a-week pomegranate during your period.",
                   "Research on pomegranate for period symptoms specifically is still early; the steak, ginger and oily fish have stronger evidence.",
               ]),
        Ritual(id: "period_ginger", title: "Fresh ginger tea",
               amount: "A thumb of fresh ginger (about 2-3 cm), sliced and steeped 10 minutes, twice a day on the first 3 days.",
               icon: "cup.and.saucer", part: .day, defaultMinutes: 10 * 60 + 30,
               periodOnly: true, periodDayLimit: 3,
               why: "Ginger is one of the best-studied foods for period cramps. In several trials, ginger in the first days of the period eased pain noticeably.",
               facts: [
                   "Start it on day 1, when cramps are usually strongest.",
                   "Add lemon and a little raw honey if it's too sharp.",
               ]),
        Ritual(id: "kiwi", title: "Kiwis before bed",
               amount: "1 to 2 kiwis, about 2 hours before sleep.",
               icon: "moon", part: .night, defaultMinutes: 20 * 60 + 30,
               why: "Kiwi is one of the few foods tested specifically for sleep, and the results were surprisingly good.",
               facts: [
                   "In a 4-week study, people who ate 2 kiwis before bed fell asleep about 35% faster and slept longer.",
                   "Rich in serotonin, folate and vitamin C. One kiwi covers a full day of vitamin C.",
                   "Its fibre and the enzyme actinidin keep digestion moving.",
               ]),
        Ritual(id: "night_tea", title: "Spiced night tea",
               amount: "Ceylon cinnamon, 2 cloves, 1 star anise and 5 Biosil drops.",
               icon: "cup.and.saucer.fill", part: .night, defaultMinutes: 21 * 60 + 30,
               why: "This warm, naturally sweet tea closes the kitchen for the night and calms digestion.",
               facts: [
                   "Ceylon cinnamon, unlike cheap cassia, is very low in coumarin, so it's safe to drink every day.",
                   "Cinnamon helps keep blood sugar steady overnight.",
                   "Cloves are among the most antioxidant-rich spices measured. Star anise soothes the stomach.",
               ]),
        Ritual(id: "evoo_night", title: "End with olive oil",
               amount: "1 tbsp extra virgin olive oil to close the day.",
               icon: "drop.fill", part: .night, defaultMinutes: 22 * 60 + 15,
               why: "One last spoon of 'good calories': the polyphenols keep working while your body repairs overnight.",
               facts: [
                   "Night is when skin repair peaks, and the oil's fats and vitamin E support it.",
                   "A small dose of healthy fat helps you stay full, so there's no late-night snacking.",
               ]),
    ]

    static func ritual(_ id: String) -> Ritual? { all.first { $0.id == id } }
}
