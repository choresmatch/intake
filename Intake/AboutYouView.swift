import SwiftUI

/// One-time "About you" questionnaire, shown right after the first sign-in (or "Not now").
/// Answers are saved in the profile, sync with the account and feed every AI prompt.
struct AboutYouView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Step = .age
    @State private var forward = true
    @State private var age = 28
    @State private var gender: Gender?
    @State private var workout: WorkoutFrequency?
    @State private var diet = 5
    @State private var health = 5
    @State private var looks = 5
    @State private var issues: Set<String> = []
    @State private var showWelcome = false
    @State private var finishedTick = 0
    @State private var prefilled = false

    enum Step: Int, CaseIterable {
        case age, gender, workout, diet, health, looks, issues, summary
    }

    var body: some View {
        ZStack {
            backdrop

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 24)
                    .padding(.top, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        header
                        content
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .id(step)
                    .transition(.asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                }
                .scrollBounceBehavior(.basedOnSize)

                VStack(spacing: 10) {
                    Button(step == .summary ? "That's correct" : "Continue") {
                        if step == .summary { confirm() } else { advance() }
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: canContinue))
                    .disabled(!canContinue)

                    if step == .summary {
                        Button("Edit answers") {
                            forward = false
                            step = .age
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .frame(maxWidth: 560)
                .sensoryFeedback(.success, trigger: finishedTick)
            }

            if showWelcome {
                WelcomeCard(name: store.profile.name)
                    .overlay { ConfettiBurst() }
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .onAppear { prefill() }
        .animation(Motion.smooth, value: step)
        .animation(Motion.smooth, value: showWelcome)
        .sensoryFeedback(.success, trigger: showWelcome)
        .sensoryFeedback(.impact(weight: .light), trigger: step)
    }

    // MARK: Backdrop

    private var backdrop: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            Circle()
                .fill(Theme.petal)
                .frame(width: 440, height: 440)
                .blur(radius: 90)
                .offset(x: step.rawValue.isMultiple(of: 2) ? 150 : -150, y: -320)
            Circle()
                .fill(Theme.greenSoft)
                .frame(width: 300, height: 300)
                .blur(radius: 90)
                .offset(x: step.rawValue.isMultiple(of: 2) ? -170 : 170, y: 300)
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .smooth(duration: 1.2), value: step)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 14) {
            Button {
                back()
            } label: {
                IconTile(systemName: "chevron.left", size: 44, fill: Theme.surface)
            }
            .buttonStyle(PressableStyle())
            .opacity(step == .age ? 0 : 1)
            .disabled(step == .age)
            .accessibilityLabel("Back")

            HStack(spacing: 5) {
                ForEach(Step.allCases, id: \.self) { s in
                    Capsule()
                        .fill(s.rawValue <= step.rawValue ? Theme.green : Theme.text.opacity(0.1))
                        .frame(height: 5)
                }
            }
            .animation(Motion.fill, value: step)
            .accessibilityElement()
            .accessibilityLabel("Question \(step.rawValue + 1) of \(Step.allCases.count)")

            Button("Skip") { skip() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .frame(height: 44)
                .opacity(step == .summary ? 0 : 1)
                .disabled(step == .summary)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel(step == .age && !store.profile.name.isEmpty
                      ? "Nice to meet you, \(store.profile.name)"
                      : "About you · \(step.rawValue + 1) of \(Step.allCases.count)")
            Text(title)
                .font(.system(size: 38, weight: .regular))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var title: String {
        switch step {
        case .age: "How old\nare you?"
        case .gender: "How do you\nidentify?"
        case .workout: "Do you\nwork out?"
        case .diet: "How happy are you\nwith your diet?"
        case .health: "And with\nyour health?"
        case .looks: "And with how\nyou look?"
        case .issues: "Do you have any problems\nwith the following?"
        case .summary: "Here's what\nyou told us"
        }
    }

    private var subtitle: String {
        switch step {
        case .age: "Needs shift with age. This tunes your calories and nutrients."
        case .gender: "It helps us estimate how much energy you need."
        case .workout: "We'll match portions and protein to how much you move."
        case .diet: "Be honest, there's no wrong answer. Drag the dial."
        case .health: "Energy, sleep, digestion. How do you feel overall?"
        case .looks: "Skin, body, the mirror check. Your plan leans into what matters most to you."
        case .issues: "Snoring, cramps, low energy… flag anything that bothers you. Your plan works on these first."
        case .summary: "Every scan and meal is tuned to this. Tap Edit on any line to change it."
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch step {
        case .age: AgeCard(age: $age)
        case .gender: genderPicker
        case .workout: workoutPicker
        case .diet: RatingCard(label: "Your diet", symbol: "fork.knife", value: $diet, palette: .diet)
        case .health: RatingCard(label: "Your health", symbol: "heart", value: $health, palette: .health)
        case .looks: RatingCard(label: "Your looks", symbol: "sparkles", value: $looks, palette: .looks)
        case .issues: issuesPicker
        case .summary: SummaryCard(rows: summaryRows) { editStep in
            forward = true
            step = editStep
        }
        }
    }

    // MARK: Issues

    private static let issueOptions: [(name: String, symbol: String)] = [
        ("Snoring", "moon.zzz"),
        ("Weak voice", "waveform"),
        ("Cramps", "bolt"),
        ("Bloating", "circle.hexagongrid"),
        ("Low energy", "battery.25percent"),
        ("Poor sleep", "bed.double"),
        ("Acne", "dot.circle"),
        ("Brain fog", "cloud.fog"),
        ("Constipation", "circle.dotted"),
        ("Joint pain", "figure.walk"),
        ("Hair thinning", "arrow.down.circle"),
        ("Stress", "heart.circle"),
    ]

    private var orderedIssues: [String] {
        Self.issueOptions.map(\.name).filter { issues.contains($0) }
    }

    private var issuesPicker: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            issueChip("None of these", symbol: "checkmark", isNone: true)
            ForEach(Self.issueOptions, id: \.name) { option in
                issueChip(option.name, symbol: option.symbol, isNone: false)
            }
        }
        .sensoryFeedback(.selection, trigger: issues)
    }

    private func issueChip(_ name: String, symbol: String, isNone: Bool) -> some View {
        let selected = isNone ? issues.isEmpty : issues.contains(name)
        return Button {
            if isNone {
                issues.removeAll()
            } else if issues.contains(name) {
                issues.remove(name)
            } else {
                issues.insert(name)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? Theme.greenDeep : Theme.muted)
                Text(name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.greenDeep)
                }
            }
            .padding(.horizontal, 13)
            .frame(height: 52)
            .background(selected ? Theme.greenSoft : Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? Theme.green : Color.white.opacity(0.7), lineWidth: selected ? 2 : 1)
            }
            .shadow(color: Theme.text.opacity(0.04), radius: 12, y: 5)
        }
        .buttonStyle(PressableStyle())
        .animation(Motion.quick, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Summary

    private var summaryRows: [(symbol: String, label: String, value: String, editStep: Step)] {
        [
            ("calendar", "Age", "\(age) years", .age),
            ("person", "Gender", gender?.title ?? "Prefer not to say", .gender),
            ("dumbbell", "Workouts", workout?.title ?? "Not really", .workout),
            ("fork.knife", "Diet", "\(diet)/10 · \(moodText(diet))", .diet),
            ("heart", "Health", "\(health)/10 · \(moodText(health))", .health),
            ("sparkles", "Looks", "\(looks)/10 · \(moodText(looks))", .looks),
            ("stethoscope", "Concerns", orderedIssues.isEmpty ? "None flagged" : orderedIssues.joined(separator: ", "), .issues),
        ]
    }

    private func moodText(_ value: Int) -> String {
        switch value {
        case 0...2: "Not at all"
        case 3...4: "Not great"
        case 5...6: "It's okay"
        case 7...8: "Pretty good"
        default: "Love it"
        }
    }

    private var genderPicker: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ForEach([Gender.female, .male]) { g in
                    Button { gender = g } label: { genderTile(g) }
                        .buttonStyle(PressableStyle())
                }
            }
            Button { gender = .unspecified } label: {
                OptionRow(symbol: Gender.unspecified.symbol, title: Gender.unspecified.title,
                          subtitle: nil, selected: gender == .unspecified)
            }
            .buttonStyle(PressableStyle())
        }
        .sensoryFeedback(.selection, trigger: gender)
    }

    private func genderTile(_ g: Gender) -> some View {
        let selected = gender == g
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                SelectionDot(selected: selected)
            }
            Spacer(minLength: 0)
            Image(systemName: g.symbol)
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(Theme.text.opacity(0.85))
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            Text(g.title)
                .font(.title3)
                .foregroundStyle(Theme.text)
        }
        .padding(18)
        .frame(height: 210)
        .background {
            SoftMesh(palette: g == .female ? .looks : .diet, animated: selected)
                .opacity(selected ? 1 : 0.55)
        }
        .clipShape(.rect(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(selected ? Theme.green : Color.white.opacity(0.7), lineWidth: selected ? 2.5 : 1)
        }
        .shadow(color: Theme.text.opacity(selected ? 0.1 : 0.04), radius: 18, y: 8)
        .animation(Motion.quick, value: selected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var workoutPicker: some View {
        VStack(spacing: 10) {
            ForEach(WorkoutFrequency.allCases) { w in
                Button { workout = w } label: {
                    OptionRow(symbol: w.symbol, title: w.title, subtitle: w.subtitle, selected: workout == w)
                }
                .buttonStyle(PressableStyle())
            }
        }
        .sensoryFeedback(.selection, trigger: workout)
    }

    // MARK: Flow

    /// Starting again from Settings keeps the answers already on file.
    private func prefill() {
        guard !prefilled else { return }
        prefilled = true
        let p = store.profile
        if let saved = p.age { age = saved }
        if let saved = p.gender { gender = saved }
        if let saved = p.workout { workout = saved }
        if let saved = p.dietSatisfaction { diet = saved }
        if let saved = p.healthSatisfaction { health = saved }
        if let saved = p.looksSatisfaction { looks = saved }
        issues = Set(p.issues ?? [])
    }

    private var canContinue: Bool {
        switch step {
        case .gender: gender != nil
        case .workout: workout != nil
        default: true
        }
    }

    private func advance() {
        guard let next = Step(rawValue: step.rawValue + 1) else { confirm(); return }
        forward = true
        step = next
    }

    private func back() {
        guard let prev = Step(rawValue: step.rawValue - 1) else { return }
        forward = false
        step = prev
    }

    /// Saves everything, plays the welcome burst, then hands over to the home page.
    private func confirm() {
        var p = store.profile
        p.age = age
        p.gender = gender
        p.workout = workout
        p.dietSatisfaction = diet
        p.healthSatisfaction = health
        p.looksSatisfaction = looks
        p.issues = orderedIssues.isEmpty ? nil : orderedIssues
        store.profile = p

        showWelcome = true
        finishedTick += 1
        Task {
            try? await Task.sleep(for: .seconds(2.8))
            var done = store.profile
            done.aboutCompletedAt = .now
            store.profile = done
        }
    }

    /// Skipping keeps whatever was answered so far and never asks again.
    private func skip() {
        var p = store.profile
        if step.rawValue > Step.age.rawValue { p.age = age }
        p.gender = gender
        p.workout = workout
        p.aboutCompletedAt = .now
        store.profile = p
    }
}

// MARK: - Summary card

private struct SummaryCard: View {
    let rows: [(symbol: String, label: String, value: String, editStep: AboutYouView.Step)]
    let onEdit: (AboutYouView.Step) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardLabel("Did we get that right?")
                .padding(.leading, 4)
                .padding(.bottom, 12)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: 14) {
                        IconTile(systemName: row.symbol, size: 44, fill: Theme.surfaceSoft, tint: Theme.text)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.label)
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                            Text(row.value)
                                .font(.headline)
                                .foregroundStyle(Theme.text)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 8)
                        Button("Edit") { onEdit(row.editStep) }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.greenDeep)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 16)
                    if index < rows.count - 1 {
                        Divider().overlay(Theme.hairline).padding(.leading, 74)
                    }
                }
            }
            .card(radius: 26)
        }
    }
}

// MARK: - Welcome

private struct WelcomeCard: View {
    let name: String

    var body: some View {
        VStack(spacing: 16) {
            IconTile(systemName: "party.popper", size: 72, fill: Theme.green, tint: Theme.onAccent)
            Text(name.isEmpty ? "Welcome!" : "Welcome, \(name)!")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text("Everything you told us now shapes every scan and meal.")
                .font(.body)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: 360)
        .background(Theme.surface, in: .rect(cornerRadius: 36, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(Color.white.opacity(0.7), lineWidth: 1)
        }
        .shadow(color: Theme.text.opacity(0.12), radius: 30, y: 14)
        .padding(24)
    }
}

// MARK: - Age

private struct AgeCard: View {
    @Binding var age: Int
    @State private var position: Int?
    private let range = Array(13...90)
    private let tick: CGFloat = 14

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(age)")
                    .font(.system(size: 96, weight: .light))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(age)))
                    .foregroundStyle(Theme.text)
                Text("YEARS")
                    .font(.footnote.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(Theme.text.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 34)
            .animation(Motion.quick, value: age)

            ZStack(alignment: .top) {
                GeometryReader { geo in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            ForEach(range, id: \.self) { value in
                                tickView(value)
                                    .frame(width: tick)
                                    .id(value)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $position, anchor: .center)
                    .contentMargins(.horizontal, max(0, geo.size.width / 2 - tick / 2), for: .scrollContent)
                }
                .frame(height: 74)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                           .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                }

                Pointer()
                    .fill(Theme.green)
                    .overlay(Pointer().stroke(Theme.onAccent.opacity(0.35), lineWidth: 1))
                    .frame(width: 18, height: 16)
                    .offset(y: -12)
                    .shadow(color: Theme.green.opacity(0.5), radius: 6, y: 2)
            }
            .padding(.bottom, 26)
        }
        .background { SoftMesh(palette: .age) }
        .clipShape(.rect(cornerRadius: 36, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(Color.white.opacity(0.7), lineWidth: 1)
        }
        .shadow(color: Theme.text.opacity(0.06), radius: 22, y: 10)
        .sensoryFeedback(.selection, trigger: age)
        .onAppear { position = age }
        .onChange(of: position) { _, new in
            if let new { age = new }
        }
        .accessibilityElement()
        .accessibilityLabel("Age")
        .accessibilityValue("\(age) years")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: age = min(90, age + 1)
            case .decrement: age = max(13, age - 1)
            @unknown default: break
            }
            position = age
        }
    }

    private func tickView(_ value: Int) -> some View {
        let major = value % 5 == 0
        return VStack(spacing: 8) {
            Capsule()
                .fill(Theme.text.opacity(major ? 0.55 : 0.22))
                .frame(width: major ? 2 : 1.5, height: major ? 30 : 18)
            Text(major ? "\(value)" : " ")
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.text.opacity(0.5))
                .fixedSize()
        }
        .frame(height: 74, alignment: .top)
        .padding(.top, 10)
    }
}

// MARK: - Rating dial

private struct RatingCard: View {
    let label: String
    let symbol: String
    @Binding var value: Int
    let palette: SoftMesh.Palette

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(label)
                    .font(.title3)
                    .foregroundStyle(Theme.text)
                Spacer()
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.55), in: .circle)
            }

            RatingDial(value: $value)
                .frame(height: 230)

            HStack {
                stepButton("minus") { value = max(0, value - 1) }
                Spacer()
                Text(mood)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .contentTransition(.opacity)
                    .animation(Motion.quick, value: mood)
                Spacer()
                stepButton("plus") { value = min(10, value + 1) }
            }
        }
        .padding(22)
        .background { SoftMesh(palette: palette) }
        .clipShape(.rect(cornerRadius: 36, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(Color.white.opacity(0.7), lineWidth: 1)
        }
        .shadow(color: Theme.text.opacity(0.06), radius: 22, y: 10)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value) out of 10, \(mood)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(10, value + 1)
            case .decrement: value = max(0, value - 1)
            @unknown default: break
            }
        }
    }

    private var mood: String {
        switch value {
        case 0...2: "Not at all"
        case 3...4: "Not great"
        case 5...6: "It's okay"
        case 7...8: "Pretty good"
        default: "Love it"
        }
    }

    private func stepButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.55), in: .circle)
        }
        .buttonStyle(PressableStyle())
    }
}

/// Half-circle gauge from 0 (left) to 10 (right) with a green pointer; drag anywhere to set it.
private struct RatingDial: View {
    @Binding var value: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let r = min(w / 2 - 22, h - 40)
            let c = CGPoint(x: w / 2, y: h - 18)
            let fraction = Double(value) / 10
            let theta = Angle.degrees(180 + 180 * fraction)

            ZStack {
                // Track and filled part.
                Circle()
                    .trim(from: 0.5, to: 1)
                    .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: r * 2, height: r * 2)
                    .position(c)
                Circle()
                    .trim(from: 0.5, to: 0.5 + 0.5 * fraction)
                    .stroke(Theme.text.opacity(0.75), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: r * 2, height: r * 2)
                    .position(c)

                // Tick dots.
                ForEach(0...10, id: \.self) { i in
                    let a = Angle.degrees(180 + 18 * Double(i))
                    Circle()
                        .fill(Theme.text.opacity(i <= value ? 0.5 : 0.18))
                        .frame(width: 4, height: 4)
                        .position(point(c, r - 14, a))
                }

                // Dotted line from the pointer toward the centre.
                Path { p in
                    p.move(to: point(c, r - 24, theta))
                    p.addLine(to: point(c, r * 0.62, theta))
                }
                .stroke(Theme.text.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [1, 5]))

                Pointer()
                    .fill(Theme.green)
                    .overlay(Pointer().stroke(Theme.onAccent.opacity(0.35), lineWidth: 1))
                    .frame(width: 20, height: 18)
                    .shadow(color: Theme.green.opacity(0.55), radius: 6, y: 2)
                    .rotationEffect(theta - .degrees(270))
                    .position(point(c, r + 12, theta))

                // Value.
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(value)")
                        .font(.system(size: 84, weight: .light))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(value)))
                    Text("/10")
                        .font(.title3)
                        .foregroundStyle(Theme.text.opacity(0.5))
                }
                .foregroundStyle(Theme.text)
                .position(x: c.x, y: c.y - 46)
            }
            .animation(Motion.quick, value: value)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let dx = g.location.x - c.x
                        let dy = g.location.y - c.y
                        var deg = atan2(dy, dx) * 180 / .pi   // -180...0 on the top half
                        if deg > 0 { deg = dx < 0 ? -180 : 0 }
                        let v = Int(((deg + 180) / 180 * 10).rounded())
                        let clamped = max(0, min(10, v))
                        if clamped != value { value = clamped }
                    }
            )
        }
    }

    private func point(_ c: CGPoint, _ radius: CGFloat, _ a: Angle) -> CGPoint {
        CGPoint(x: c.x + radius * cos(a.radians), y: c.y + radius * sin(a.radians))
    }
}

// MARK: - Shared pieces

/// Downward-pointing rounded triangle, the gauge marker.
private struct Pointer: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 2, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - 2, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 4), control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX + 2, y: rect.maxY - 2))
        p.addQuadCurve(to: CGPoint(x: rect.midX - 2, y: rect.maxY - 2), control: CGPoint(x: rect.midX, y: rect.maxY + 1))
        p.addLine(to: CGPoint(x: rect.minX + 3, y: rect.minY + 4))
        p.addQuadCurve(to: CGPoint(x: rect.minX + 2, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

private struct OptionRow: View {
    let symbol: String
    let title: String
    let subtitle: String?
    let selected: Bool

    var body: some View {
        HStack(spacing: 14) {
            IconTile(systemName: symbol, size: 52, fill: selected ? Theme.green : Theme.surfaceSoft,
                     tint: selected ? Theme.onAccent : Theme.text)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            SelectionDot(selected: selected)
        }
        .padding(14)
        .background(selected ? Theme.greenSoft : Theme.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(selected ? Theme.green : Color.clear, lineWidth: 2)
        }
        .shadow(color: Theme.text.opacity(0.05), radius: 16, y: 6)
        .animation(Motion.quick, value: selected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SelectionDot: View {
    let selected: Bool
    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Theme.text.opacity(selected ? 0 : 0.18), lineWidth: 1.5)
                .background(Circle().fill(selected ? Theme.green : Color.white.opacity(0.5)))
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(width: 26, height: 26)
        .animation(Motion.quick, value: selected)
    }
}

/// Slowly drifting pastel mesh, the glowing fill behind the questionnaire cards.
struct SoftMesh: View {
    enum Palette { case age, diet, health, looks }
    let palette: Palette
    var animated: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let peach = Color(hex: 0xF8D3BC)

    private var colors: [Color] {
        switch palette {
        case .age:
            [Theme.surface, Theme.petal, Theme.petalDeep,
             Theme.greenSoft, Theme.surface, Theme.petal,
             Theme.green.opacity(0.45), Theme.greenSoft, Theme.surface]
        case .diet:
            [Theme.greenSoft, Theme.surface, Theme.petal,
             Theme.green.opacity(0.55), Theme.greenSoft, Theme.surface,
             Theme.surface, Theme.green.opacity(0.4), Theme.greenSoft]
        case .health:
            [Theme.petal, Theme.surface, Theme.greenSoft,
             Self.peach, Theme.petal, Theme.surface,
             Theme.surface, Self.peach, Theme.petalDeep]
        case .looks:
            [Theme.surface, Theme.petal, Theme.petalDeep,
             Theme.petal, Theme.surface, Self.peach,
             Theme.petalDeep, Theme.petal, Theme.surface]
        }
    }

    var body: some View {
        if reduceMotion || !animated {
            mesh(t: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                mesh(t: ctx.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func mesh(t: Double) -> some View {
        let a = Float(sin(t * 0.55)) * 0.14
        let b = Float(cos(t * 0.45)) * 0.14
        return MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5 + a * 0.6, 0], [1, 0],
            [0, 0.5 + b * 0.6], [0.5 + a, 0.5 + b], [1, 0.5 - a * 0.6],
            [0, 1], [0.5 - b * 0.6, 1], [1, 1]
        ], colors: colors)
    }
}
