import SwiftUI

struct ScanFlowView: View {
    let kind: ScanKind
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    enum Step: Equatable {
        case consent, setup, camera, result(ScanRecord), locked(Date)
    }

    // Starts empty so the camera never opens before we know whether consent is needed.
    @State private var step: Step?

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            switch step {
            case .none:
                Color.clear
            case .consent?:
                ConsentView(onAllow: {
                    store.profile.aiConsent = true
                    withAnimation(Motion.smooth) { step = kind == .body ? .setup : .camera }
                }, onCancel: { dismiss() })
                .transition(.opacity)
            case .setup?:
                BodySetupView(onContinue: { withAnimation(Motion.smooth) { step = .camera } }, onClose: { dismiss() })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .camera?:
                ScanCameraView(kind: kind, onClose: { dismiss() }, onResult: { scan in
                    withAnimation(Motion.smooth) { step = .result(scan) }
                })
                .transition(.opacity)
            case .locked(let next)?:
                ScanLockedView(kind: kind, next: next, last: store.lastScan(kind), onClose: { dismiss() }) { last in
                    withAnimation(Motion.smooth) { step = .result(last) }
                }
                .transition(.opacity)
            case .result(let scan)?:
                NavigationStack {
                    ScanResultView(scan: scan, onPlanReady: { dismiss() })
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { dismiss() } label: { Image(systemName: "xmark") }
                                    .tint(Theme.text)
                            }
                        }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .onAppear {
            guard step == nil else { return }
            if let next = store.nextScanAllowed(kind) { step = .locked(next) }
            else if !store.profile.aiConsent { step = .consent }
            else if kind == .body { step = .setup }
            else { step = .camera }
        }
    }
}

// MARK: - Monthly limit

struct ScanLockedView: View {
    let kind: ScanKind
    let next: Date
    let last: ScanRecord?
    let onClose: () -> Void
    let onOpenLast: (ScanRecord) -> Void

    private var daysLeft: Int {
        max(1, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: next).day ?? 1)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button(action: onClose) { Image(systemName: "xmark").font(.headline) }
                    .tint(Theme.text)
                    .frame(width: 48, height: 48)
                    .background(Theme.surface, in: .rect(cornerRadius: 17, style: .continuous))
                Spacer()
            }
            Spacer()
            IconTile(systemName: "calendar", size: 84, fill: Theme.petal, tint: Theme.text)
            Text("Next \(kind == .face ? "face" : "body") scan in \(daysLeft) day\(daysLeft == 1 ? "" : "s")")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text("Scans unlock once a month, on \(next.formatted(.dateTime.weekday(.wide).day().month(.wide))). Real change takes weeks to show, so monthly scans give you an honest before and after.")
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            if let last {
                Button("See my last results") { onOpenLast(last) }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 8)
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Consent

struct ConsentView: View {
    let onAllow: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Spacer()
                    Button("Not now", action: onCancel)
                        .foregroundStyle(Theme.muted)
                }
                IconTile(systemName: "lock.shield", size: 72, fill: Theme.petal, tint: Theme.text)
                Text("Before your first scan")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(Theme.text)

                VStack(alignment: .leading, spacing: 16) {
                    ConsentRow(icon: "camera", title: "What is sent", text: "The photo you take, plus your goal, weight and height if you enter them, and your scan results when building a plan.")
                    ConsentRow(icon: "sparkles", title: "Why", text: "To analyse your skin or body and create your meal plan.")
                    ConsentRow(icon: "server.rack", title: "Who receives it", text: "Rork's AI service passes it through the Vercel AI Gateway to Google Gemini. If Gemini is unavailable, Anthropic Claude or OpenAI is used instead.")
                    ConsentRow(icon: "iphone", title: "What stays here", text: "Your photos, scans, plans and weight history are saved only on this iPhone.")
                }
                .padding(20)
                .card(radius: 28)

                VStack(alignment: .leading, spacing: 8) {
                    CardLabel("Privacy policies")
                    Link("Google (Gemini)", destination: URL(string: "https://policies.google.com/privacy")!)
                    Link("Vercel", destination: URL(string: "https://vercel.com/legal/privacy-policy")!)
                    Link("Anthropic", destination: URL(string: "https://www.anthropic.com/legal/privacy")!)
                    Link("OpenAI", destination: URL(string: "https://openai.com/policies/privacy-policy")!)
                }
                .font(.subheadline)

                Text("You can turn this off anytime in your profile. Scans stop working while it is off.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)

                Button("Allow and continue", action: onAllow)
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ConsentRow: View {
    let icon: String
    let title: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(systemName: icon, size: 40, fill: Theme.greenSoft, tint: Theme.greenDeep)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline.weight(.medium)).foregroundStyle(Theme.text)
                Text(text).font(.subheadline).foregroundStyle(Theme.muted)
            }
        }
    }
}

// MARK: - Body setup

struct BodySetupView: View {
    @Environment(AppStore.self) private var store
    let onContinue: () -> Void
    let onClose: () -> Void

    @State private var goal: BodyGoal = .lose
    @State private var weight = ""
    @State private var height = ""
    @State private var change: Double = 5
    @State private var physique: PhysiqueGoal?
    @State private var days = 4
    @State private var place: TrainingPlace = .gym

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Button(action: onClose) { Image(systemName: "xmark").font(.headline) }
                        .tint(Theme.text)
                        .frame(width: 48, height: 48)
                        .background(Theme.surface, in: .rect(cornerRadius: 17, style: .continuous))
                    Spacer()
                }
                Text("Body scan")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(Theme.text)
                Text("A few facts make your plan far more accurate.")
                    .foregroundStyle(Theme.muted)

                VStack(alignment: .leading, spacing: 10) {
                    CardLabel("Goal")
                    Picker("Goal", selection: $goal) {
                        ForEach(BodyGoal.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if goal != .maintain {
                    VStack(alignment: .leading, spacing: 10) {
                        CardLabel("How much to \(goal.short)")
                        HStack {
                            Text("\(Int(change)) kg")
                                .font(.system(size: 34, weight: .regular))
                                .foregroundStyle(Theme.text)
                                .contentTransition(.numericText())
                            Spacer()
                            Stepper("", value: $change.animation(Motion.quick), in: 1...40, step: 1).labelsHidden()
                        }
                        .padding(18)
                        .card(radius: 26, tone: .petal)
                    }
                }

                HStack(spacing: 12) {
                    NumberField(title: "Weight", unit: "kg", text: $weight)
                    NumberField(title: "Height", unit: "cm", text: $height)
                }

                TrainingQuestions(physique: $physique, days: $days, place: $place)

                Button("Continue to camera") {
                    var p = store.profile
                    p.goal = goal
                    p.targetChangeKg = change
                    if let physique { p.physique = physique }
                    p.trainingDays = days
                    p.trainingPlace = place
                    if let h = Double(height.replacingOccurrences(of: ",", with: ".")), h > 80, h < 250 { p.heightCm = h }
                    store.profile = p
                    if let w = Double(weight.replacingOccurrences(of: ",", with: ".")), w > 25, w < 350 {
                        store.logWeight(w)
                    }
                    onContinue()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            goal = store.profile.goal
            change = store.profile.targetChangeKg
            if let w = store.currentWeight { weight = String(format: "%.1f", w) }
            if let h = store.profile.heightCm { height = String(Int(h)) }
            physique = store.profile.physique
            days = store.profile.trainingDays ?? 4
            place = store.profile.trainingPlace ?? .gym
        }
    }
}

struct NumberField: View {
    let title: String
    let unit: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardLabel(title)
            HStack {
                TextField("", text: $text, prompt: Text("0").foregroundStyle(Theme.muted.opacity(0.5)))
                    .keyboardType(.decimalPad)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(unit).foregroundStyle(Theme.muted)
            }
            .padding(16)
            .card(radius: 22)
        }
    }
}
