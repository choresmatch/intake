import SwiftUI

struct PlanView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Entitlement.self) private var entitlement
    @State private var celebration: UUID?
    @State private var selectedDay: Int?
    @State private var rebuilding = false
    @State private var errorText: String?
    @State private var swapping: UUID?
    @State private var swappedTick = 0
    @State private var showCheckIn = false

    private let swapReasons: [(String, String)] = [
        ("Something different", "something different"),
        ("Quicker to make", "something quicker to make, under 15 minutes"),
        ("Cheaper", "a cheaper option with everyday ingredients"),
        ("Lighter", "something lighter that still keeps them full"),
        ("I don't have the ingredients", "a version with more common ingredients"),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if let plan = store.plan, entitlement.isPaid {
                    planBody(plan)
                } else if store.plan != nil {
                    LockedPlanView()
                } else {
                    emptyState
                }
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Plan")
        }
        .fullScreenCover(isPresented: $rebuilding) { PlanBuildingView() }
        .sheet(isPresented: $showCheckIn) { CheckInView() }
        .sensoryFeedback(.success, trigger: swappedTick)
        .overlay { if let celebration { ConfettiBurst().id(celebration).allowsHitTesting(false) } }
        .sensoryFeedback(.success, trigger: celebration)
    }

    private func celebrate() {
        let id = UUID()
        celebration = id
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            if celebration == id { celebration = nil }
        }
    }

    private func changesCard(_ changes: [String], week: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardLabel("What changed in week \(week)", color: Theme.text.opacity(0.6))
                Spacer()
                CornerBadge(systemName: "wand.and.stars")
            }
            ForEach(changes, id: \.self) { change in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.greenDeep)
                        .padding(.top, 2)
                    Text(change)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 28, tone: .petal)
    }

    private func swapMenu(_ meal: Meal, day: DayPlan, plan: MealPlan) -> some View {
        Menu {
            Section("Swap for…") {
                ForEach(swapReasons, id: \.0) { label, reason in
                    Button(label) { swap(meal, day: day, plan: plan, reason: reason) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                if swapping == meal.id {
                    ProgressView().controlSize(.small).tint(Theme.text)
                    Text("Finding a swap…")
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                    Text("Swap")
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.surfaceSoft, in: .capsule)
        }
        .disabled(swapping != nil)
        .accessibilityLabel("Swap \(meal.name)")
    }

    private func swap(_ meal: Meal, day: DayPlan, plan: MealPlan, reason: String) {
        guard store.profile.aiConsent else { errorText = AIError.noConsent.errorDescription; return }
        errorText = nil
        swapping = meal.id
        Task {
            do {
                let new = try await AIService.swapMeal(meal, reason: reason, plan: plan, dayMeals: day.meals,
                                                       face: store.latestFace, body: store.latestBody,
                                                       goal: store.latestBody?.goal ?? store.profile.goal,
                                                       about: store.profile.aboutSummary)
                withAnimation(Motion.smooth) { store.replaceMeal(day: day.day, mealID: meal.id, with: new) }
                swappedTick += 1
            } catch {
                errorText = ScanResultView.describe(error).replacingOccurrences(of: "Your scan is saved — ", with: "")
            }
            swapping = nil
        }
    }

    private func planBody(_ plan: MealPlan) -> some View {
        let dayIndex = min(plan.days.count - 1, selectedDay ?? plan.todayIndex)
        let day = plan.days[dayIndex]
        let eatenKcal = day.meals.filter(\.eaten).reduce(0) { $0 + $1.calories }
        let totalKcal = day.meals.reduce(0) { $0 + $1.calories }

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    if let week = plan.week, week > 1 {
                        Text("WEEK \(week)")
                            .font(.caption.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.greenDeep)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Theme.greenSoft, in: .capsule)
                    }
                    Text(plan.title)
                        .font(.system(size: 30, weight: .regular))
                        .foregroundStyle(Theme.text)
                    Text(plan.focus)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }

                if let changes = plan.changes, !changes.isEmpty {
                    changesCard(changes, week: plan.week ?? 2)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(plan.days.enumerated()), id: \.element.id) { index, d in
                            let date = Calendar.current.date(byAdding: .day, value: index, to: plan.startDay) ?? .now
                            let selected = index == dayIndex
                            Button {
                                withAnimation(Motion.quick) { selectedDay = index }
                            } label: {
                                VStack(spacing: 4) {
                                    Text(date.formatted(.dateTime.weekday(.abbreviated)))
                                        .font(.caption.weight(.semibold))
                                    Text("\(Calendar.current.component(.day, from: date))")
                                        .font(.title3.weight(.medium))
                                    Circle()
                                        .fill(d.meals.allSatisfy(\.eaten) ? Theme.green : .clear)
                                        .frame(width: 6, height: 6)
                                }
                                .foregroundStyle(selected ? Theme.canvas : Theme.text)
                                .frame(width: 56, height: 80)
                                .background(selected ? Theme.text : Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: selectedDay)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        CardLabel("Eaten today", color: Theme.text.opacity(0.6))
                        Spacer()
                        CornerBadge(systemName: "flame")
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(eatenKcal)")
                            .font(.system(size: 40, weight: .regular))
                            .foregroundStyle(Theme.text)
                            .contentTransition(.numericText())
                        Text("/ \(totalKcal) kcal")
                            .foregroundStyle(Theme.text.opacity(0.55))
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.5))
                            Capsule().fill(Theme.green)
                                .frame(width: max(10, geo.size.width * (totalKcal > 0 ? Double(eatenKcal) / Double(totalKcal) : 0)))
                        }
                    }
                    .frame(height: 10)
                }
                .padding(20)
                .card(radius: 30, tone: .petal)
                .animation(Motion.quick, value: eatenKcal)

                if let booster = day.booster, !booster.isEmpty {
                    HStack(alignment: .top, spacing: 12) {
                        IconTile(systemName: "bolt.heart", size: 44, fill: Theme.greenSoft, tint: Theme.greenDeep)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("TODAY'S BOOSTER")
                                .font(.caption.weight(.semibold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.greenDeep)
                            Text(booster)
                                .font(.subheadline)
                                .foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .card(radius: 24)
                }

                VStack(spacing: 10) {
                    ForEach(day.meals) { meal in
                        VStack(alignment: .leading, spacing: 0) {
                            MealRow(meal: meal) { store.toggleMeal(day: day.day, mealID: meal.id) }
                            HStack(alignment: .top, spacing: 10) {
                                Text(meal.detail)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.muted)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if !meal.eaten {
                                    swapMenu(meal, day: day, plan: plan)
                                }
                            }
                            .padding(.leading, 74)
                            .padding(.trailing, 14)
                            .padding(.bottom, 14)
                            .padding(.top, -4)
                        }
                        .card(radius: 24)
                        .opacity(swapping == meal.id ? 0.6 : 1)
                        .transition(.opacity)
                    }
                }

                RitualsCard { celebrate() }
                    .padding(.top, 8)

                TrainingCard()
                    .padding(.top, 8)

                if let errorText {
                    Text(errorText).font(.subheadline).foregroundStyle(Theme.warning)
                }

                Button { showCheckIn = true } label: {
                    Label(store.checkInDue ? "Weekly check-in: adapt next week" : "Check in & adapt my plan",
                          systemImage: "wand.and.stars")
                }
                .buttonStyle(PrimaryButtonStyle())

                Button {
                    rebuild()
                } label: {
                    HStack {
                        if rebuilding { ProgressView().tint(Theme.text) }
                        Text(rebuilding ? "Rebuilding…" : "Rebuild plan from my latest scans")
                    }
                }
                .buttonStyle(SoftButtonStyle())
                .disabled(rebuilding)

                Text(AIService.disclaimer)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            IconTile(systemName: "fork.knife", size: 84, fill: Theme.petal, tint: Theme.text)
            Text("Your plan starts with a scan")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Theme.text)
            Text("Scan your face for a skin-first plan, or your body to gain or lose weight.")
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button("Face scan") { router.activeScan = .face }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Body scan") { router.activeScan = .body }
                    .buttonStyle(SoftButtonStyle())
            }
            .padding(.top, 8)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }

    private func rebuild() {
        guard store.profile.aiConsent else { errorText = AIError.noConsent.errorDescription; return }
        rebuilding = true
        errorText = nil
        Task {
            do {
                let plan = try await AIService.buildPlan(face: store.latestFace, body: store.latestBody, goal: store.latestBody?.goal ?? store.profile.goal, about: store.profile.aboutSummary)
                store.plan = plan
                selectedDay = nil
            } catch {
                errorText = (error as? LocalizedError)?.errorDescription ?? "Couldn't rebuild. Try again."
            }
            rebuilding = false
        }
    }
}
