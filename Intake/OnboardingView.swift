import SwiftUI

struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(AuthManager.self) private var auth
    @State private var name = ""
    @State private var goal: BodyGoal = .lose
    @State private var appeared = false
    @State private var step: Step = .intro
    /// True when the account step was reached from "Get started" (details already filled in).
    @State private var detailsReady = false
    @FocusState private var nameFocused: Bool

    private enum Step { case intro, account }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            Circle()
                .fill(Theme.petal)
                .frame(width: 420, height: 420)
                .blur(radius: 80)
                .offset(x: 140, y: -300)
                .ignoresSafeArea()
            Circle()
                .fill(Theme.greenSoft)
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: -160, y: step == .account ? -120 : 260)
                .ignoresSafeArea()

            ScrollView {
                Group {
                    switch step {
                    case .intro: intro
                    case .account: account
                    }
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(Motion.smooth, value: step)
        .onAppear { withAnimation(Motion.fill) { appeared = true } }
    }

    // MARK: Intro

    private var intro: some View {
        VStack(alignment: .leading, spacing: 26) {
            Image("onboarding_hero")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 280)
                .clipShape(.rect(cornerRadius: 40, style: .continuous))
                .clipped()
                .shadow(color: Theme.text.opacity(0.14), radius: 20, y: 10)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared ? 1 : 0.94)

            VStack(alignment: .leading, spacing: 8) {
                Text("You are\nwhat you eat.")
                    .font(.system(size: 42, weight: .regular))
                    .foregroundStyle(Theme.text)
                Text("Scan your face and body. Get a meal plan built for your skin and your goal.")
                    .font(.body)
                    .foregroundStyle(Theme.muted)
            }

            VStack(alignment: .leading, spacing: 10) {
                CardLabel("Your first name")
                TextField("", text: $name, prompt: Text("Alex").foregroundStyle(Theme.muted.opacity(0.6)))
                    .font(.title3)
                    .foregroundStyle(Theme.text)
                    .textContentType(.givenName)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .padding(18)
                    .card(radius: 22)
            }

            VStack(alignment: .leading, spacing: 10) {
                CardLabel("Your main goal")
                HStack(spacing: 8) {
                    ForEach(BodyGoal.allCases) { g in
                        Button {
                            goal = g
                        } label: {
                            Text(g.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(goal == g ? Theme.canvas : Theme.text)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(goal == g ? Theme.text : Theme.surfaceSoft, in: .capsule)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .sensoryFeedback(.selection, trigger: goal)
            }

            VStack(spacing: 6) {
                Button("Get started") {
                    nameFocused = false
                    if auth.user != nil {
                        finish()
                    } else {
                        detailsReady = true
                        step = .account
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .sensoryFeedback(.success, trigger: store.profile.onboarded)

                if auth.user == nil {
                    Button("I already have an account") {
                        nameFocused = false
                        detailsReady = false
                        step = .account
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.greenDeep)
                    .padding(.vertical, 10)
                }
            }

            Text(AIService.disclaimer)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                removal: .move(edge: .leading).combined(with: .opacity)))
    }

    // MARK: Account

    private var account: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack {
                Button {
                    step = .intro
                } label: {
                    IconTile(systemName: "chevron.left", size: 44, fill: Theme.surface)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Back")
                Spacer()
            }

            ZStack {
                RoundedRectangle(cornerRadius: 40, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.greenSoft, Theme.green.opacity(0.55)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                LineArt(name: "body_line", color: Theme.onAccent.opacity(0.55))
                    .padding(26)
                    .clipped()
                VStack {
                    HStack {
                        Spacer()
                        Image(systemName: "checkmark.icloud.fill")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 52, height: 52)
                            .background(Theme.surface.opacity(0.85), in: .circle)
                    }
                    Spacer()
                }
                .padding(18)
            }
            .frame(height: 220)
            .clipShape(.rect(cornerRadius: 40, style: .continuous))
            .clipped()

            VStack(alignment: .leading, spacing: 8) {
                Text(detailsReady ? "Keep your\nprogress safe." : "Welcome\nback.")
                    .font(.system(size: 42, weight: .regular))
                    .foregroundStyle(Theme.text)
                Text(detailsReady
                     ? "Sign in to back up your scans, photos, plan and weigh-ins, and pick up on any iPhone."
                     : "Sign in to bring back your scans, photos, plan and weigh-ins.")
                    .font(.body)
                    .foregroundStyle(Theme.muted)
            }

            SignInButtons(onSignedIn: afterSignIn)

            if detailsReady {
                Button("Not now") { finish() }
                    .buttonStyle(SoftButtonStyle())
            }

            Text("Your data is saved on this iPhone first and synced privately to your account. Only you can see it.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .trailing).combined(with: .opacity)))
    }

    // MARK: Actions

    private func afterSignIn() {
        // A restored account is already onboarded and opens straight into the app.
        guard !store.profile.onboarded else { return }
        if detailsReady || !name.trimmingCharacters(in: .whitespaces).isEmpty {
            finish()
        } else {
            step = .intro
        }
    }

    private func finish() {
        var p = store.profile
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty || p.name.isEmpty { p.name = trimmed }
        p.goal = goal
        p.onboarded = true
        store.profile = p
    }
}
