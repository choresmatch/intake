import SwiftUI

nonisolated enum CyclePhase: String, Sendable {
    case period, follicular, ovulation, luteal

    var title: String {
        switch self {
        case .period: "Period"
        case .follicular: "Follicular"
        case .ovulation: "Ovulation"
        case .luteal: "Luteal"
        }
    }

    var symbol: String {
        switch self {
        case .period: "drop.fill"
        case .follicular: "leaf"
        case .ovulation: "sun.max"
        case .luteal: "moon"
        }
    }

    /// What to eat in this phase.
    var foodTip: String {
        switch self {
        case .period: "Steak on the first 3 days, a pomegranate every day, fresh ginger tea for cramps, and oily fish."
        case .follicular: "Energy is rising: a great time for hard training and fresh, colourful meals."
        case .ovulation: "Keep protein high and eat plenty of fibre and leafy greens."
        case .luteal: "Cravings come now: slow carbs like oats and sweet potato, and magnesium from pumpkin seeds and dark chocolate."
        }
    }
}

/// Today tab: where she is in her cycle, the next period, and what to eat now.
struct PeriodCard: View {
    @Environment(AppStore.self) private var store
    @State private var showEdit = false
    @State private var loggedTick = 0

    private var profile: Profile { store.profile }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardLabel("Your cycle")
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 14) {
                if let day = profile.cycleDay(on: .now), let phase = profile.cyclePhase(on: .now) {
                    HStack(spacing: 12) {
                        IconTile(systemName: phase.symbol, size: 52,
                                 fill: phase == .period ? Theme.petalDeep : Theme.petal, tint: Theme.text)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(phase == .period ? "Period · day \(day)" : "Day \(day) · \(phase.title)")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(Theme.text)
                            if let next = profile.nextPeriodStart, phase != .period {
                                Text("Next period \(next.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        Spacer(minLength: 0)
                        Button { showEdit = true } label: {
                            IconTile(systemName: "slider.horizontal.3", size: 40, fill: Theme.surfaceSoft)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Edit cycle")
                    }

                    Text(phase.foodTip)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)

                    if phase != .period {
                        Button("My period started today") { logToday() }
                            .buttonStyle(SoftButtonStyle())
                    }
                } else {
                    HStack(spacing: 12) {
                        IconTile(systemName: "drop", size: 52, fill: Theme.petal, tint: Theme.text)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Track your period")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(Theme.text)
                            Text("Your plan adapts on period days: steak, pomegranate and ginger.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Button("Log my last period") { showEdit = true }
                        .buttonStyle(SoftButtonStyle())
                }
            }
            .padding(16)
            .card(radius: 30, tone: .petal)
        }
        .sheet(isPresented: $showEdit) { PeriodSheet() }
        .sensoryFeedback(.success, trigger: loggedTick)
    }

    private func logToday() {
        var p = store.profile
        p.periodStarts = PeriodSheet.adding(.now, to: p.periodStarts)
        store.profile = p
        loggedTick += 1
    }
}

struct PeriodSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var start = Date.now
    @State private var cycle = 28
    @State private var length = 5

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Last period started", selection: $start, in: ...Date.now, displayedComponents: .date)
                }
                Section {
                    Stepper("Cycle length: \(cycle) days", value: $cycle, in: 21...45)
                    Stepper("Period lasts: \(length) days", value: $length, in: 2...10)
                } footer: {
                    Text("Count from the first day of one period to the first day of the next. Not sure? Leave 28. It gets more accurate as you log periods.")
                }
                if store.profile.tracksCycle {
                    Section {
                        Button("Stop tracking", role: .destructive) {
                            var p = store.profile
                            p.periodStarts = nil
                            p.cycleLength = nil
                            p.periodLength = nil
                            store.profile = p
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Your cycle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var p = store.profile
                        p.periodStarts = Self.adding(start, to: p.periodStarts)
                        p.cycleLength = cycle
                        p.periodLength = length
                        store.profile = p
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            let p = store.profile
            start = p.lastPeriodStart ?? .now
            cycle = p.cycleDays
            length = p.periodDays
        }
    }

    /// Adds a start date (one per day, at most 12 kept, oldest dropped).
    static func adding(_ date: Date, to starts: [Date]?) -> [Date] {
        let cal = Calendar.current
        var list = (starts ?? []).filter { !cal.isDate($0, inSameDayAs: date) }
        list.append(cal.startOfDay(for: date))
        list.sort()
        return Array(list.suffix(12))
    }
}
