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
    @State private var showCalendar = false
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
                        Button { showCalendar = true } label: {
                            IconTile(systemName: "calendar", size: 40, fill: Theme.surfaceSoft)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Cycle calendar")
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
        .sheet(isPresented: $showCalendar) { CycleCalendarView() }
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

/// Month calendar: logged periods, predicted periods and likely ovulation days.
struct CycleCalendarView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: .now)) ?? .now
    @State private var picked: Date?

    private let cal = Calendar.current
    private let periodColor = Color(hex: 0xE0627A)

    private enum Mark { case logged, predicted, ovulation, none }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    weekdayRow
                    grid
                    legend
                    Text("Tap a day to log when a period started. Predictions are estimates from your logged cycles. Don't use them as birth control.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Cycle calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog(dialogTitle, isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }),
                                titleVisibility: .visible) {
                if let day = picked {
                    if isLoggedStart(day) {
                        Button("Remove this period start", role: .destructive) { removeStart(day) }
                    } else {
                        Button("My period started this day") { logStart(day) }
                    }
                }
                Button("Cancel", role: .cancel) { picked = nil }
            }
        }
    }

    private var header: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").font(.headline) }
                .frame(width: 44, height: 44)
                .accessibilityLabel("Previous month")
            Spacer()
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.text)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").font(.headline) }
                .frame(width: 44, height: 44)
                .accessibilityLabel("Next month")
        }
        .tint(Theme.text)
    }

    private var weekdayRow: some View {
        let symbols = cal.veryShortWeekdaySymbols
        let first = cal.firstWeekday - 1
        let ordered = Array(symbols[first...] + symbols[..<first])
        return HStack(spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { _, s in
                Text(s).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
            }
        }
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                if let day { dayCell(day) } else { Color.clear.frame(height: 44) }
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let mark = self.mark(for: day)
        let isToday = cal.isDateInToday(day)
        let future = day > .now
        return Button { if !future { picked = day } } label: {
            Text("\(cal.component(.day, from: day))")
                .font(.subheadline.weight(isToday ? .bold : .regular))
                .foregroundStyle(mark == .logged ? .white : Theme.text)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    switch mark {
                    case .logged: Circle().fill(periodColor)
                    case .predicted: Circle().strokeBorder(periodColor, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    case .ovulation: Circle().fill(Color(hex: 0x8FC7F0).opacity(0.45))
                    case .none: Color.clear
                    }
                }
                .overlay(alignment: .bottom) {
                    if isToday { Circle().fill(Theme.text).frame(width: 5, height: 5).offset(y: 2) }
                }
        }
        .buttonStyle(PressableStyle())
        .disabled(future)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
    }

    private var legend: some View {
        HStack(spacing: 16) {
            legendItem(Circle().fill(periodColor), "Period")
            legendItem(Circle().strokeBorder(periodColor, style: StrokeStyle(lineWidth: 2, dash: [3, 2])), "Predicted")
            legendItem(Circle().fill(Color(hex: 0x8FC7F0).opacity(0.45)), "Likely ovulation")
        }
        .font(.caption)
        .foregroundStyle(Theme.muted)
    }

    private func legendItem(_ shape: some View, _ text: String) -> some View {
        HStack(spacing: 6) { shape.frame(width: 14, height: 14); Text(text) }
    }

    // MARK: Data

    /// Cells for the month, with nils before day 1 so weekdays line up.
    private var days: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = cal.component(.weekday, from: month)
        let lead = (weekday - cal.firstWeekday + 7) % 7
        return Array(repeating: nil, count: lead) + range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    private func mark(for day: Date) -> Mark {
        let p = store.profile
        let starts = (p.periodStarts ?? []).map { cal.startOfDay(for: $0) }
        let d = cal.startOfDay(for: day)
        for s in starts {
            if let n = cal.dateComponents([.day], from: s, to: d).day, (0..<p.periodDays).contains(n) { return .logged }
        }
        // Predictions only from the last logged start onward.
        guard let last = starts.max(), d >= last else { return .none }
        switch p.cyclePhase(on: d) {
        case .period?: return .predicted
        case .ovulation?: return .ovulation
        default: return .none
        }
    }

    private func isLoggedStart(_ day: Date) -> Bool {
        (store.profile.periodStarts ?? []).contains { cal.isDate($0, inSameDayAs: day) }
    }

    private var dialogTitle: String {
        picked.map { $0.formatted(.dateTime.weekday(.wide).day().month(.wide)) } ?? ""
    }

    private func logStart(_ day: Date) {
        var p = store.profile
        p.periodStarts = PeriodSheet.adding(day, to: p.periodStarts)
        store.profile = p
        picked = nil
    }

    private func removeStart(_ day: Date) {
        var p = store.profile
        let rest = (p.periodStarts ?? []).filter { !cal.isDate($0, inSameDayAs: day) }
        p.periodStarts = rest.isEmpty ? nil : rest
        store.profile = p
        picked = nil
    }

    private func shift(_ months: Int) {
        if let m = cal.date(byAdding: .month, value: months, to: month) { withAnimation(Motion.quick) { month = m } }
    }
}
