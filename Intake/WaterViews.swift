import SwiftUI

/// Top of Today: one line that fills up as the day gets done.
struct DayProgressLine: View {
    @Environment(AppStore.self) private var store
    @Environment(Entitlement.self) private var entitlement

    var body: some View {
        let parts = store.dayParts(paid: entitlement.isPaid)
        let progress = store.dayProgress(paid: entitlement.isPaid)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text(progress >= 1 ? "All done ✓" : "\(Int((progress * 100).rounded()))%")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(progress >= 1 ? Theme.greenDeep : Theme.text)
                    .contentTransition(.numericText())
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceSoft)
                    Capsule()
                        .fill(Theme.green)
                        .frame(width: max(10, geo.size.width * progress))
                }
            }
            .frame(height: 10)
            .accessibilityElement()
            .accessibilityLabel("Today's progress")
            .accessibilityValue("\(Int((progress * 100).rounded())) percent")

            HStack(spacing: 14) {
                ForEach(parts) { part in
                    HStack(spacing: 4) {
                        Image(systemName: part.fraction >= 1 ? "checkmark.circle.fill" : "circle")
                            .font(.caption)
                            .foregroundStyle(part.fraction >= 1 ? Theme.green : Theme.muted)
                        Text(part.id == "workout" ? part.label : "\(part.label) \(part.done)/\(part.total)")
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(16)
        .card(radius: 24)
        .animation(Motion.smooth, value: progress)
    }
}

/// Water: tap a drop for each glass, with optional reminders every 2 hours.
struct WaterCard: View {
    @Environment(AppStore.self) private var store
    @State private var tick = 0
    @State private var permissionDenied = false

    var body: some View {
        let had = store.waterGlasses()
        let goal = store.waterGoal

        VStack(alignment: .leading, spacing: 12) {
            CardLabel("Water")
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(had)")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(Theme.text)
                        .contentTransition(.numericText())
                    Text("of \(goal) glasses")
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Text(String(format: "%.1f / %.1f L",
                                Double(had * AppStore.glassML) / 1000, Double(goal * AppStore.glassML) / 1000))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 8) {
                    ForEach(0..<max(goal, had), id: \.self) { i in
                        Button {
                            withAnimation(Motion.quick) {
                                // Tap a drop to fill up to it; tap the last full drop to empty it.
                                let target = i == had - 1 ? i : i + 1
                                store.addWater(target - had)
                            }
                            tick += 1
                        } label: {
                            Image(systemName: i < had ? "drop.fill" : "drop")
                                .font(.title3)
                                .foregroundStyle(i < had ? Color(hex: 0x4A9FE0) : Theme.muted.opacity(0.5))
                                .frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Glass \(i + 1)")
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        withAnimation(Motion.quick) { store.addWater(1) }
                        tick += 1
                    } label: {
                        Label("Add a glass", systemImage: "plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        withAnimation(Motion.quick) { store.addWater(-1) }
                    } label: {
                        Image(systemName: "minus")
                            .font(.headline)
                            .frame(width: 52, height: 52)
                            .background(Theme.surfaceSoft, in: .circle)
                            .foregroundStyle(Theme.text)
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(had == 0)
                    .accessibilityLabel("Remove a glass")
                }

                Toggle(isOn: Binding(
                    get: { store.habits.waterRemindersOn },
                    set: { on in
                        if on {
                            Task {
                                if await Reminders.requestPermission() {
                                    store.habits.waterRemindersOn = true
                                    permissionDenied = false
                                } else {
                                    permissionDenied = true
                                }
                            }
                        } else {
                            store.habits.waterRemindersOn = false
                        }
                    })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remind me to drink")
                            .foregroundStyle(Theme.text)
                        Text(permissionDenied
                             ? "Notifications are off for Intake. Turn them on in iPhone Settings."
                             : "Every 2 hours, 9am-9pm. Stops once you hit your goal.")
                            .font(.caption)
                            .foregroundStyle(permissionDenied ? Theme.warning : Theme.muted)
                    }
                }
                .tint(Theme.green)
            }
            .padding(16)
            .card(radius: 28)
        }
        .sensoryFeedback(.increase, trigger: tick)
    }
}
