import SwiftUI

struct TodayView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Entitlement.self) private var entitlement
    @State private var showSettings = false
    @State private var menuTick = 0
    @State private var showCheckIn = false
    @State private var celebration: UUID?

    private var name: String { store.profile.name.isEmpty ? "there" : store.profile.name }
    private var hasScans: Bool { !store.scans.isEmpty }

    private var scanSubtitle: String {
        guard hasScans else { return "Pick a face or body scan to begin." }
        if store.scanIsDue { return "It's been \(store.daysSinceLastScan) days. See what changed." }
        if let due = store.nextScanDue {
            return "Next monthly scan \(due.formatted(.dateTime.day().month(.wide)))."
        }
        return "Scan your face or body again."
    }

    private var subtitle: String {
        let hour = Calendar.current.component(.hour, from: .now)
        return hour < 11 ? "What will you feed your skin today?" : (hour < 17 ? "How is today's plate looking?" : "Wind down with a good dinner.")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    topBar

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Hey, \(name)")
                            .font(.system(size: 40, weight: .regular))
                            .foregroundStyle(Theme.text)
                        Text(subtitle)
                            .font(.body)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 4)

                    DayProgressLine()

                    if store.checkInDue && entitlement.isPaid {
                        weeklyCheckInCard
                    }

                    checkInCard

                    HStack(alignment: .top, spacing: 12) {
                        SkinCard { router.activeScan = .face }
                        BodyCard { router.activeScan = .body }
                    }

                    WaterCard()

                    if store.profile.gender == .female || store.profile.tracksCycle {
                        PeriodCard()
                    }

                    if store.plan == nil || entitlement.isPaid {
                        CardLabel("Today's meals")
                            .padding(.top, 8)
                            .padding(.leading, 4)
                        TodayMealsCard()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showCheckIn) { CheckInView() }
            .overlay {
                if let celebration {
                    ConfettiBurst().id(celebration)
                }
            }
            .sensoryFeedback(.success, trigger: celebration)
        }
    }

    private func celebrate() {
        let id = UUID()
        celebration = id
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            if celebration == id { celebration = nil }
        }
    }

    private var weeklyCheckInCard: some View {
        Button { showCheckIn = true } label: {
            HStack(spacing: 14) {
                IconTile(systemName: "wand.and.stars", size: 56, fill: Color.white.opacity(0.6), tint: Theme.text)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your week is done")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    Text("5 quick questions, then next week adapts to you.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text.opacity(0.65))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text.opacity(0.5))
            }
            .padding(14)
            .card(radius: 28, tone: .petal)
        }
        .buttonStyle(PressableStyle())
    }

    private var topBar: some View {
        HStack {
            Button { showSettings = true } label: {
                IconTile(systemName: "line.3.horizontal", size: 56, fill: Theme.surface)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Profile and settings")

            Spacer()

            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                .font(.subheadline)
                .foregroundStyle(Theme.muted)

            Spacer()

            Button { showSettings = true } label: { Avatar(size: 56) }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Account")
        }
        .padding(8)
        .background(Theme.surfaceSoft, in: .rect(cornerRadius: 30, style: .continuous))
    }

    private var checkInCard: some View {
        Menu {
            Section(hasScans ? "New scan" : "Start with a scan") {
                Button { router.activeScan = .face } label: {
                    Label("Face scan", image: "tab_scan")
                }
                Button { router.activeScan = .body } label: {
                    Label("Body scan", systemImage: "figure.stand")
                }
            }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(store.scanIsDue ? "Monthly scan is due" : "Check in with your skin")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(Theme.onAccent)
                        if store.scanIsDue {
                            Circle().fill(Theme.onAccent).frame(width: 7, height: 7)
                        }
                    }
                    Text(scanSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.onAccent.opacity(0.7))
                }
                Spacer()
                IconTile(systemName: "arrow.right", size: 60, fill: Color.white.opacity(0.9), tint: Theme.onAccent)
            }
            .padding(.leading, 22)
            .padding(10)
            .background(Theme.green, in: .rect(cornerRadius: 28, style: .continuous))
            .shadow(color: Theme.green.opacity(0.35), radius: 16, y: 8)
            .contentShape(.rect(cornerRadius: 28))
        }
        .menuStyle(.button)
        .buttonStyle(PressableStyle())
        .simultaneousGesture(TapGesture().onEnded { menuTick += 1 })
        .sensoryFeedback(.selection, trigger: menuTick)
        .accessibilityLabel("Start a scan")
    }
}

/// The user's latest face scan photo, or their initial.
struct Avatar: View {
    @Environment(AppStore.self) private var store
    var size: CGFloat = 56

    var body: some View {
        Group {
            if let img = store.image(named: store.latestFace?.imageFile) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Text(String(store.profile.name.prefix(1)).uppercased().ifEmpty("·"))
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.petal)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.36, style: .continuous))
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

/// Photo background shared by the skin and body cards, darkened at the bottom so white text reads.
private struct PhotoCardBackground: View {
    let image: String
    var focus: UnitPoint = .center
    var body: some View {
        Color.clear
            .overlay(alignment: Alignment(horizontal: focus.x < 0.5 ? .leading : (focus.x > 0.5 ? .trailing : .center),
                                          vertical: focus.y < 0.5 ? .top : (focus.y > 0.5 ? .bottom : .center))) {
                Image(image)
                    .resizable()
                    .scaledToFill()
                    .allowsHitTesting(false)
            }
            .clipped()
            .overlay {
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.25), location: 0),
                    .init(color: .clear, location: 0.3),
                    .init(color: .black.opacity(0.6), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
            .shadow(color: Theme.text.opacity(0.12), radius: 18, y: 8)
    }
}

/// Photo card for the skin score.
private struct SkinCard: View {
    @Environment(AppStore.self) private var store
    let action: () -> Void

    private var faces: [ScanRecord] { store.scans.filter { $0.kind == .face }.sorted { $0.date < $1.date } }

    private var trend: String {
        guard faces.count > 1, let last = faces.last else { return faces.isEmpty ? "Tap to scan your face" : "Your first reading" }
        let prev = faces[faces.count - 2]
        if last.score > prev.score { return "Better than last time" }
        if last.score < prev.score { return "A little lower this time" }
        return "Steady since last time"
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    CardLabel("Skin", color: .white.opacity(0.9))
                    Spacer()
                    CornerBadge(systemName: "heart", fill: .white.opacity(0.85))
                }
                Spacer(minLength: 60)
                if faces.count > 1 {
                    StepLine(values: faces.suffix(6).map { Double($0.score) })
                        .stroke(Theme.green, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(height: 24)
                        .padding(.bottom, 10)
                }
                Text(faces.last.map { "\($0.score)" } ?? "Scan")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.white)
                Text(trend)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(2)
                    .padding(.top, 2)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
            .background(PhotoCardBackground(image: "skin_card", focus: UnitPoint(x: 0.5, y: 0.3)))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Face scan, Skin-based meal plan")
    }
}

/// Cream "energy"-style card for the body target.
private struct BodyCard: View {
    @Environment(AppStore.self) private var store
    let action: () -> Void

    private var bars: [Double] {
        if let plan = store.plan {
            let day = plan.days[plan.todayIndex]
            return day.meals.flatMap { m in [Double(m.calories) * 0.6, Double(m.calories), Double(m.calories) * 0.75] }
        }
        return [3, 4, 2, 5, 7, 9, 6, 8, 4, 3, 5, 2]
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    CardLabel("Body", color: .white.opacity(0.9))
                    Spacer()
                    CornerBadge(systemName: "bolt", fill: .white.opacity(0.85))
                }
                Spacer(minLength: 60)
                MiniBars(values: bars, highlight: bars.count / 2, color: .white)
                    .frame(height: 24)
                    .padding(.bottom, 10)
                if let kcal = store.latestBody?.dailyCalories {
                    Text("\(kcal)")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.white)
                    Text("kcal a day")
                        .font(.footnote)
                        .foregroundStyle(Theme.green)
                        .padding(.top, 2)
                } else {
                    Text("Scan")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.white)
                    Text("Gain or lose, planned")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.top, 2)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 240, alignment: .topLeading)
            .background(PhotoCardBackground(image: "body_card", focus: UnitPoint(x: 0.5, y: 0.5)))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Body scan, Gain or lose, planned")
    }
}

struct TodayMealsCard: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if let plan = store.plan {
            let day = plan.days[plan.todayIndex]
            VStack(spacing: 10) {
                ForEach(day.meals) { meal in
                    MealRow(meal: meal) { store.toggleMeal(day: day.day, mealID: meal.id) }
                        .card(radius: 24)
                }
            }
        } else {
            Button { router.activeScan = .face } label: {
                HStack(spacing: 14) {
                    IconTile(systemName: "fork.knife", size: 48, fill: Theme.surfaceSoft, tint: Theme.greenDeep)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No meals planned yet")
                            .font(.headline.weight(.medium))
                            .foregroundStyle(Theme.text)
                        Text("Do a scan to get your first plan")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                }
                .padding(14)
                .card(radius: 24)
            }
            .buttonStyle(PressableStyle())
        }
    }
}

struct MealRow: View {
    let meal: Meal
    let toggle: () -> Void

    private var icon: String {
        switch meal.slot.lowercased() {
        case "breakfast": "cup.and.saucer"
        case "snack": "carrot"
        case "dinner": "takeoutbag.and.cup.and.straw"
        default: "fork.knife"
        }
    }

    var body: some View {
        Button { withAnimation(Motion.quick) { toggle() } } label: {
            HStack(spacing: 14) {
                IconTile(systemName: icon, size: 48,
                         fill: meal.eaten ? Theme.greenSoft : Theme.surfaceSoft,
                         tint: Theme.greenDeep)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(meal.slot): \(meal.name)")
                        .font(.headline.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .strikethrough(meal.eaten, color: Theme.muted)
                        .multilineTextAlignment(.leading)
                    Text("\(meal.calories) kcal · \(meal.benefit)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: meal.eaten ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(meal.eaten ? Theme.green : Theme.text.opacity(0.2))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: meal.eaten) { _, new in new }
    }
}
