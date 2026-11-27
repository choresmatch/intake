import SwiftUI

/// Five quick questions about the week; the AI turns the answers into next week's plan.
struct CheckInView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var energy = 3
    @State private var sleep = 3
    @State private var digestion = 3
    @State private var skin = 3
    @State private var fullness = 3
    @State private var hardest: String?
    @State private var note = ""
    @State private var adapting = false
    @State private var errorText: String?
    @FocusState private var noteFocused: Bool

    private let slots = ["Breakfast", "Lunch", "Snack", "Dinner"]

    private var mealAdherence: Int { Int(((store.plan?.adherence ?? 0) * 100).rounded()) }
    private var ritualAdherence: Int { store.ritualAdherence(days: 7) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How did\nyour week go?")
                            .font(.system(size: 38, weight: .regular))
                            .foregroundStyle(Theme.text)
                        Text("Be honest. Your answers decide what changes in next week's plan.")
                            .font(.body)
                            .foregroundStyle(Theme.muted)
                    }

                    HStack(spacing: 10) {
                        WeekStat(value: "\(mealAdherence)%", label: "Meals eaten", symbol: "fork.knife")
                        WeekStat(value: "\(ritualAdherence)%", label: "Essentials done", symbol: "sparkles")
                        WeekStat(value: "\(store.streak)", label: "Day streak", symbol: "flame")
                    }

                    ScaleQuestion(title: "Energy", prompt: "How was your energy?", low: "Drained", high: "Buzzing",
                                  symbol: "bolt", value: $energy)
                    ScaleQuestion(title: "Sleep", prompt: "How did you sleep?", low: "Restless", high: "Deeply",
                                  symbol: "moon.zzz", value: $sleep)
                    ScaleQuestion(title: "Digestion", prompt: "How did your stomach feel?", low: "Bloated", high: "Calm",
                                  symbol: "leaf", value: $digestion)
                    ScaleQuestion(title: "Skin", prompt: "How does your skin feel?", low: "Worse", high: "Clearer",
                                  symbol: "sparkles", value: $skin)
                    ScaleQuestion(title: "Fullness", prompt: "How full did the meals keep you?", low: "Hungry", high: "Too full",
                                  middle: "Just right", symbol: "fork.knife", value: $fullness)

                    VStack(alignment: .leading, spacing: 12) {
                        CardLabel("Hardest to stick to")
                        HStack(spacing: 8) {
                            ForEach(slots + ["None"], id: \.self) { slot in
                                let selected = (hardest ?? "None") == slot
                                Button {
                                    withAnimation(Motion.quick) { hardest = slot == "None" ? nil : slot }
                                } label: {
                                    Text(slot)
                                        .font(.footnote.weight(.semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .foregroundStyle(selected ? Theme.canvas : Theme.text)
                                        .padding(.vertical, 10)
                                        .frame(maxWidth: .infinity)
                                        .background(selected ? Theme.text : Theme.surfaceSoft, in: .capsule)
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                        .sensoryFeedback(.selection, trigger: hardest)
                    }
                    .padding(18)
                    .card(radius: 26)

                    VStack(alignment: .leading, spacing: 12) {
                        CardLabel("Anything else?")
                        TextField("e.g. I travel on Thursday, I'm bored of eggs…", text: $note, axis: .vertical)
                            .lineLimit(3...6)
                            .focused($noteFocused)
                            .padding(14)
                            .background(Theme.surfaceSoft, in: .rect(cornerRadius: 18, style: .continuous))
                    }
                    .padding(18)
                    .card(radius: 26)

                    if let errorText {
                        Text(errorText)
                            .font(.subheadline)
                            .foregroundStyle(Theme.warning)
                    }

                    Button { adapt() } label: {
                        Label("Adapt next week's plan", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: !adapting))
                    .disabled(adapting)

                    Text(AIService.disclaimer)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Later") { dismiss() } }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
        }
        .fullScreenCover(isPresented: $adapting) {
            PlanBuildingView(title: "Adapting your next week",
                             subtitle: "Your answers, your week and the science, checked together.",
                             stages: ["Reading your week", "Weighing your answers", "Keeping what worked", "Composing next week"])
        }
    }

    private func adapt() {
        noteFocused = false
        guard store.profile.aiConsent else { errorText = AIError.noConsent.errorDescription; return }
        guard let previous = store.plan else { return }
        let checkIn = CheckIn(energy: energy, sleep: sleep, digestion: digestion, skin: skin, fullness: fullness,
                              hardestMeal: hardest, note: note, mealAdherence: mealAdherence, ritualAdherence: ritualAdherence)
        errorText = nil
        adapting = true
        Task {
            do {
                let plan = try await AIService.adaptPlan(previous: previous, checkIn: checkIn, earlier: store.checkIns,
                                                         face: store.latestFace, body: store.latestBody,
                                                         goal: store.latestBody?.goal ?? store.profile.goal,
                                                         about: store.profile.aboutSummary)
                store.checkIns.append(checkIn)
                store.plan = plan
                adapting = false
                router.tab = .plan
                dismiss()
            } catch {
                adapting = false
                errorText = ScanResultView.describe(error).replacingOccurrences(of: "Your scan is saved — ", with: "")
            }
        }
    }
}

private struct WeekStat: View {
    let value: String
    let label: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.greenDeep)
            Text(value)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Theme.text)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card(radius: 22, tone: .petal)
    }
}

/// A 1-5 answer as five tappable pills with end labels.
struct ScaleQuestion: View {
    let title: String
    let prompt: String
    let low: String
    let high: String
    var middle: String? = nil
    let symbol: String
    @Binding var value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.greenDeep)
                    .frame(width: 30, height: 30)
                    .background(Theme.greenSoft, in: .circle)
                Text(prompt)
                    .font(.headline.weight(.medium))
                    .foregroundStyle(Theme.text)
            }
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { n in
                    Button {
                        withAnimation(Motion.quick) { value = n }
                    } label: {
                        Text("\(n)")
                            .font(.headline.weight(value == n ? .semibold : .regular))
                            .foregroundStyle(value == n ? Theme.onAccent : Theme.text)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(value == n ? Theme.green : Theme.surfaceSoft,
                                        in: .rect(cornerRadius: 16, style: .continuous))
                            .scaleEffect(value == n ? 1.04 : 1)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("\(title) \(n) of 5")
                }
            }
            .sensoryFeedback(.selection, trigger: value)
            HStack {
                Text(low)
                Spacer()
                if let middle { Text(middle); Spacer() }
                Text(high)
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
        }
        .padding(18)
        .card(radius: 26)
    }
}
