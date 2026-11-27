import SwiftUI

/// "Bulky or slim?", days a week, gym or home. Used in body-scan setup and training setup.
struct TrainingQuestions: View {
    @Binding var physique: PhysiqueGoal?
    @Binding var days: Int
    @Binding var place: TrainingPlace

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                CardLabel("Do you want to be bulky or slim?")
                HStack(spacing: 10) {
                    ForEach(PhysiqueGoal.allCases) { goal in
                        let selected = physique == goal
                        Button { withAnimation(Motion.quick) { physique = goal } } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: goal.symbol)
                                    .font(.title2)
                                    .foregroundStyle(selected ? Theme.canvas : Theme.greenDeep)
                                Text(goal.title)
                                    .font(.headline.weight(.semibold))
                                    .foregroundStyle(selected ? Theme.canvas : Theme.text)
                                Text(goal.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(selected ? Theme.canvas.opacity(0.8) : Theme.muted)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
                            .padding(16)
                            .background(selected ? Theme.text : Theme.surface, in: .rect(cornerRadius: 24, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .sensoryFeedback(.selection, trigger: physique)
            }

            VStack(alignment: .leading, spacing: 10) {
                CardLabel("Training days a week")
                Picker("Days", selection: $days) {
                    ForEach(2...6, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 10) {
                CardLabel("Where do you train?")
                Picker("Place", selection: $place) {
                    ForEach(TrainingPlace.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

/// Asks the training questions, then builds the program.
struct TrainingSetupSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var physique: PhysiqueGoal?
    @State private var days = 4
    @State private var place: TrainingPlace = .gym
    @State private var time = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: .now) ?? .now
    @State private var building = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Your training program")
                        .font(.system(size: 30, weight: .regular))
                        .foregroundStyle(Theme.text)
                    Text("Built from the strongest research on muscle growth and fat loss, around your goal and your week.")
                        .foregroundStyle(Theme.muted)

                    TrainingQuestions(physique: $physique, days: $days, place: $place)

                    VStack(alignment: .leading, spacing: 10) {
                        CardLabel("Remind me to train at")
                        DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }

                    if let errorText {
                        Text(errorText).font(.subheadline).foregroundStyle(Theme.warning)
                    }

                    Button {
                        build()
                    } label: {
                        HStack(spacing: 10) {
                            if building { ProgressView().tint(Theme.onAccent) }
                            Text(building ? "Building your program…" : "Build my program")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: physique != nil && !building))
                    .disabled(physique == nil || building)
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onAppear {
            let p = store.profile
            physique = p.physique
            days = p.trainingDays ?? 4
            place = p.trainingPlace ?? .gym
            if let m = p.workoutMinutes {
                time = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now) ?? time
            }
        }
        .interactiveDismissDisabled(building)
    }

    private func build() {
        guard store.profile.aiConsent else { errorText = AIError.noConsent.errorDescription; return }
        var p = store.profile
        p.physique = physique
        p.trainingDays = days
        p.trainingPlace = place
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        p.workoutMinutes = (c.hour ?? 18) * 60 + (c.minute ?? 0)
        store.profile = p
        building = true
        errorText = nil
        Task {
            do {
                store.program = try await AIService.buildProgram(profile: p, body: store.latestBody, weightKg: store.currentWeight)
                building = false
                dismiss()
            } catch {
                building = false
                errorText = ScanResultView.describe(error)
            }
        }
    }
}

/// In the Plan tab: this week's training.
struct TrainingCard: View {
    @Environment(AppStore.self) private var store
    @State private var showSetup = false
    @State private var openSession: WorkoutSession?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CardLabel("Training")
                Spacer()
                if store.program != nil {
                    Button("Adjust") { showSetup = true }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.greenDeep)
                }
            }
            .padding(.horizontal, 4)

            if let program = store.program {
                programBody(program)
            } else {
                emptyBody
            }
        }
        .sheet(isPresented: $showSetup) { TrainingSetupSheet() }
        .sheet(item: $openSession) { WorkoutSessionSheet(session: $0) }
    }

    private var emptyBody: some View {
        Button { showSetup = true } label: {
            HStack(spacing: 14) {
                IconTile(systemName: "dumbbell", size: 56, fill: Theme.petal, tint: Theme.text)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Build my training program")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    Text("Bulky or slim: a gym plan made for your goal.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
            }
            .padding(14)
            .card(radius: 28)
        }
        .buttonStyle(PressableStyle())
    }

    private func programBody(_ program: WorkoutProgram) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(program.title)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.text)
                Text(program.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(store.workoutsLast28Days) workouts in the last 4 weeks")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.greenDeep)
                    .padding(.top, 2)
            }

            VStack(spacing: 0) {
                ForEach(program.sessions.sorted { $0.weekday < $1.weekday }) { session in
                    let isToday = session.weekday == Calendar.current.component(.weekday, from: .now)
                    Button { openSession = session } label: {
                        HStack(spacing: 12) {
                            Text(String(session.weekdayName.prefix(3)))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(isToday ? Theme.canvas : Theme.text)
                                .frame(width: 44, height: 44)
                                .background(isToday ? Theme.text : Theme.surfaceSoft, in: .circle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.title)
                                    .font(.headline.weight(.medium))
                                    .foregroundStyle(Theme.text)
                                Text("\(session.exercises.count) exercises · \(session.minutes) min · \(session.focus)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            if isToday && store.isWorkoutDone() {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                            } else {
                                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 14)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .card(radius: 26)

            if !program.extras.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(program.extras, id: \.self) { rule in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.greenDeep).padding(.top, 3)
                            Text(rule).font(.subheadline).foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(radius: 24, tone: .petal)
            }
        }
    }
}

/// One workout: exercises, sets, reps, rest, form cues, and "done".
struct WorkoutSessionSheet: View {
    let session: WorkoutSession
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private var isToday: Bool { session.weekday == Calendar.current.component(.weekday, from: .now) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.weekdayName.uppercased())
                            .font(.caption.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.greenDeep)
                        Text(session.title)
                            .font(.system(size: 30, weight: .regular))
                            .foregroundStyle(Theme.text)
                        Text("\(session.focus) · about \(session.minutes) min")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }

                    ForEach(Array(session.exercises.enumerated()), id: \.element.id) { index, ex in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("\(index + 1). \(ex.name)")
                                    .font(.headline.weight(.semibold))
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(ex.sets) × \(ex.reps)")
                                    .font(.headline.weight(.medium))
                                    .foregroundStyle(Theme.greenDeep)
                            }
                            HStack(spacing: 12) {
                                Label(restText(ex.restSeconds), systemImage: "timer")
                                if !ex.effort.isEmpty { Label(ex.effort, systemImage: "gauge.with.dots.needle.67percent") }
                            }
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                            if !ex.tip.isEmpty {
                                Text(ex.tip)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(radius: 22)
                    }

                    if let finisher = session.finisher {
                        VStack(alignment: .leading, spacing: 6) {
                            CardLabel("Finisher")
                            Text(finisher).foregroundStyle(Theme.text)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(radius: 22, tone: .petal)
                    }

                    if let progression = store.program?.progression, !progression.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CardLabel("How to progress")
                            ForEach(progression, id: \.self) { Text("• \($0)").font(.subheadline).foregroundStyle(Theme.text) }
                        }
                        .padding(.top, 4)
                    }

                    if isToday {
                        let done = store.isWorkoutDone()
                        Button(done ? "Done today ✓" : "Mark workout done") {
                            withAnimation(Motion.quick) { store.toggleWorkout() }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .sensoryFeedback(.success, trigger: done)
                        .padding(.top, 8)
                    }
                }
                .padding(20)
            }
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func restText(_ seconds: Int) -> String {
        seconds >= 60 ? "Rest \(seconds / 60)\(seconds % 60 == 0 ? "" : ":\(String(format: "%02d", seconds % 60))") min" : "Rest \(seconds) s"
    }
}
