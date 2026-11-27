import SwiftUI
import UIKit

// MARK: - Today card

/// The daily protocol as check-offs: progress ring, streak, part-of-day tabs and rows.
struct RitualsCard: View {
    @Environment(AppStore.self) private var store
    var onAllDone: () -> Void = {}

    @State private var part: RitualPart = .current
    @State private var detail: Ritual?
    @State private var showManage = false
    @State private var permissionDenied = false
    @State private var tick = 0

    private var today: [Ritual] { store.rituals() }
    private var core: [Ritual] { store.coreRituals() }
    private var doneCount: Int { core.filter { store.isDone($0) }.count }
    private var progress: Double { store.ritualProgress() }

    private var nextUp: Ritual? {
        let now = Calendar.current.component(.hour, from: .now) * 60 + Calendar.current.component(.minute, from: .now)
        let open = core.filter { !store.isDone($0) }
        return open.first { store.minutes(for: $0) >= now - 30 } ?? open.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardLabel("Daily essentials")
                Spacer()
                StreakPill(days: store.streak)
            }
            .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 16) {
                header
                partTabs
                rows
                if !store.habits.remindersOn { remindersBanner }
            }
            .padding(16)
            .card(radius: 30)
        }
        .sheet(item: $detail) { ritual in
            RitualDetailSheet(ritual: ritual)
        }
        .sheet(isPresented: $showManage) { ManageRitualsSheet() }
        .alert("Notifications are off", isPresented: $permissionDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Not now", role: .cancel) { }
        } message: {
            Text("Allow notifications for Intake in Settings to get a nudge at the right time.")
        }
        .sensoryFeedback(.selection, trigger: part)
    }

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Theme.surfaceSoft, lineWidth: 7)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Theme.green, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(doneCount)/\(core.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
            }
            .frame(width: 62, height: 62)
            .animation(Motion.fill, value: progress)

            VStack(alignment: .leading, spacing: 3) {
                Text(progress >= 1 ? "All done today" : (progress >= AppStore.streakThreshold ? "Streak saved for today" : "Today's essentials"))
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                if let nextUp, progress < 1 {
                    Text("Next: \(nextUp.title(on: .now)) · \(Ritual.timeText(store.minutes(for: nextUp)))")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                } else {
                    Text("Your body thanks you. See you tomorrow.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 0)
            Button { showManage = true } label: {
                IconTile(systemName: "slider.horizontal.3", size: 40, fill: Theme.surfaceSoft)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Manage daily essentials and reminders")
        }
    }

    private var partTabs: some View {
        HStack(spacing: 6) {
            ForEach(RitualPart.allCases) { p in
                let items = today.filter { $0.part == p }
                let done = items.filter { store.isDone($0) }.count
                Button {
                    withAnimation(Motion.quick) { part = p }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: p.symbol).font(.footnote.weight(.semibold))
                        Text(p.title).font(.subheadline.weight(.semibold))
                        if !items.isEmpty && done == items.count {
                            Image(systemName: "checkmark").font(.caption2.weight(.bold))
                        }
                    }
                    .foregroundStyle(part == p ? Theme.canvas : Theme.text)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity)
                    .background(part == p ? Theme.text : Theme.surfaceSoft, in: .capsule)
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    @ViewBuilder
    private var rows: some View {
        let items = today.filter { $0.part == part }
        if items.isEmpty {
            Text("Nothing planned here today.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        } else {
            VStack(spacing: 4) {
                ForEach(items) { ritual in
                    RitualRow(ritual: ritual,
                              time: store.minutes(for: ritual),
                              done: store.isDone(ritual),
                              open: { detail = ritual },
                              toggle: { toggle(ritual) })
                }
            }
            .transition(.opacity)
        }
    }

    private var remindersBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Theme.greenDeep)
            Text("Get a gentle nudge at the right time.")
                .font(.subheadline)
                .foregroundStyle(Theme.text)
            Spacer(minLength: 4)
            Button("Turn on") {
                Task {
                    if await Reminders.requestPermission() {
                        store.habits.remindersOn = true
                    } else {
                        permissionDenied = true
                    }
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.green, in: .capsule)
        }
        .padding(12)
        .background(Theme.greenSoft.opacity(0.6), in: .rect(cornerRadius: 20, style: .continuous))
    }

    private func toggle(_ ritual: Ritual) {
        let wasComplete = progress >= 1
        withAnimation(Motion.quick) { store.toggle(ritual) }
        tick += 1
        if !wasComplete && store.ritualProgress() >= 1 { onAllDone() }
    }
}

struct RitualRow: View {
    let ritual: Ritual
    let time: Int
    let done: Bool
    let open: () -> Void
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    IconTile(systemName: ritual.icon, size: 44,
                             fill: done ? Theme.greenSoft : Theme.surfaceSoft, tint: Theme.greenDeep)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ritual.title(on: .now))
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.text)
                            .strikethrough(done, color: Theme.muted)
                        Text(ritual.trainingOnly ? "On training days · tap for why" : "\(Ritual.timeText(time)) · tap for why")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Button(action: toggle) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26))
                    .foregroundStyle(done ? Theme.green : Theme.text.opacity(0.2))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: done) { _, new in new }
            .accessibilityLabel(done ? "Mark \(ritual.title) not done" : "Mark \(ritual.title) done")
        }
        .padding(.vertical, 4)
    }
}

struct StreakPill: View {
    let days: Int
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .foregroundStyle(days > 0 ? Color(hex: 0xF08A3C) : Theme.muted)
                .symbolEffect(.bounce, value: days)
            Text(days == 1 ? "1 day" : "\(days) days")
                .contentTransition(.numericText())
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(days > 0 ? Color(hex: 0xFCE9D8) : Theme.surfaceSoft, in: .capsule)
        .animation(Motion.quick, value: days)
        .accessibilityLabel("\(days) day streak")
    }
}

// MARK: - Why it works

struct RitualDetailSheet: View {
    let ritual: Ritual
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var frequency: String {
        if ritual.trainingOnly { return "On training days" }
        if let days = ritual.weekdays {
            let symbols = Calendar.current.shortWeekdaySymbols
            return days.sorted().map { symbols[$0 - 1] }.joined(separator: ", ")
        }
        return "Every day"
    }

    var body: some View {
        let done = store.isDone(ritual)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    IconTile(systemName: ritual.icon, size: 72, fill: Theme.petal, tint: Theme.text)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .frame(width: 36, height: 36)
                            .background(Theme.surfaceSoft, in: .circle)
                    }
                    .accessibilityLabel("Close")
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Label(ritual.part.title, systemImage: ritual.part.symbol)
                        Text("·")
                        Text(ritual.trainingOnly ? frequency : "\(Ritual.timeText(store.minutes(for: ritual))) · \(frequency)")
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.greenDeep)
                    Text(ritual.title(on: .now))
                        .font(.system(size: 32, weight: .regular))
                        .foregroundStyle(Theme.text)
                    Text(ritual.amount)
                        .font(.body)
                        .foregroundStyle(Theme.muted)
                }

                VStack(alignment: .leading, spacing: 10) {
                    CardLabel("Why it works")
                    Text(ritual.why)
                        .font(.body)
                        .foregroundStyle(Theme.text)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(radius: 26, tone: .petal)

                VStack(alignment: .leading, spacing: 14) {
                    CardLabel("What surprises people")
                    ForEach(ritual.facts, id: \.self) { fact in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "sparkle")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.greenDeep)
                                .frame(width: 26, height: 26)
                                .background(Theme.greenSoft, in: .circle)
                            Text(fact)
                                .font(.subheadline)
                                .foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(radius: 26)

                Button {
                    withAnimation(Motion.quick) { store.toggle(ritual) }
                } label: {
                    Label(done ? "Done today" : "Mark as done", systemImage: done ? "checkmark.circle.fill" : "circle")
                }
                .buttonStyle(PrimaryButtonStyle())
                .sensoryFeedback(.success, trigger: done) { _, new in new }

                Text(AIService.disclaimer)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .padding(24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.canvas)
    }
}

// MARK: - Manage

struct ManageRitualsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var permissionDenied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Reminders", isOn: Binding(
                        get: { store.habits.remindersOn },
                        set: { on in
                            if on {
                                Task {
                                    if await Reminders.requestPermission() { store.habits.remindersOn = true }
                                    else { permissionDenied = true }
                                }
                            } else {
                                store.habits.remindersOn = false
                            }
                        }))
                } footer: {
                    Text("One notification per item at its time, plus a nudge when your weekly scan and check-in are due.")
                }

                ForEach(RitualPart.allCases) { part in
                    Section(part.title) {
                        ForEach(RitualCatalog.all.filter { $0.part == part }) { ritual in
                            ritualRow(ritual)
                        }
                    }
                }

                Section {
                    Button("Reset times to default") { store.habits.times = [:] }
                        .disabled(store.habits.times.isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Daily essentials")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert("Notifications are off", isPresented: $permissionDenied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                Button("Not now", role: .cancel) { }
            } message: {
                Text("Allow notifications for Intake in Settings to get reminders.")
            }
        }
    }

    @ViewBuilder
    private func ritualRow(_ ritual: Ritual) -> some View {
        let enabled = store.isEnabled(ritual)
        Toggle(isOn: Binding(
            get: { enabled },
            set: { on in
                if on { store.habits.disabled.removeAll { $0 == ritual.id } }
                else if !store.habits.disabled.contains(ritual.id) { store.habits.disabled.append(ritual.id) }
            })) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ritual.title)
                    if ritual.trainingOnly {
                        Text("On training days").font(.footnote).foregroundStyle(Theme.muted)
                    } else if ritual.weekdays != nil {
                        Text("Mon, Wed, Fri").font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
            } icon: {
                Image(systemName: ritual.icon).foregroundStyle(Theme.greenDeep)
            }
        }
        if enabled && !ritual.trainingOnly {
            DatePicker("Time", selection: timeBinding(ritual), displayedComponents: .hourAndMinute)
                .foregroundStyle(Theme.muted)
        }
    }

    private func timeBinding(_ ritual: Ritual) -> Binding<Date> {
        Binding(
            get: {
                let m = store.minutes(for: ritual)
                return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                store.habits.times[ritual.id] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            })
    }
}
