import SwiftUI

/// Apple and Google sign-in, styled for Intake. Signing in also merges and syncs data.
struct SignInButtons: View {
    @Environment(SyncService.self) private var sync
    @Environment(AuthManager.self) private var auth
    var onSignedIn: () -> Void = {}

    @State private var pending: String?

    var body: some View {
        VStack(spacing: 10) {
            Button {
                go("apple")
            } label: {
                label(provider: "apple", text: "Continue with Apple") {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 18, weight: .medium))
                }
                .foregroundStyle(Theme.canvas)
                .background(Theme.text, in: .capsule)
            }
            .buttonStyle(PressableStyle())

            Button {
                go("google")
            } label: {
                label(provider: "google", text: "Continue with Google") {
                    GoogleMark()
                }
                .foregroundStyle(Theme.text)
                .background(Theme.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
        }
        .disabled(pending != nil)
        .sensoryFeedback(.success, trigger: auth.user?.id)
    }

    private func label(provider: String, text: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 10) {
            if pending == provider {
                ProgressView().tint(provider == "apple" ? Theme.canvas : Theme.text)
            } else {
                icon()
            }
            Text(pending == provider ? "Signing in…" : text)
                .font(.headline)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 17)
        .contentShape(.capsule)
    }

    private func go(_ provider: String) {
        pending = provider
        Task {
            await sync.signIn(provider: provider)
            pending = nil
            if auth.user != nil { onSignedIn() }
        }
    }
}

/// A simple four-colour "G" so the Google button reads at a glance.
private struct GoogleMark: View {
    var body: some View {
        Text("G")
            .font(.system(size: 19, weight: .bold, design: .rounded))
            .foregroundStyle(
                AngularGradient(colors: [Color(hex: 0xEA4335), Color(hex: 0xFBBC05), Color(hex: 0x34A853),
                                         Color(hex: 0x4285F4), Color(hex: 0xEA4335)],
                                center: .center)
            )
    }
}

/// A one-line description of where the cloud copy stands.
struct SyncStatusLabel: View {
    @Environment(SyncService.self) private var sync

    var body: some View {
        HStack(spacing: 8) {
            switch sync.status {
            case .syncing:
                ProgressView().controlSize(.mini)
                Text("Syncing…")
            case .synced(let date):
                Image(systemName: "checkmark.icloud.fill").foregroundStyle(Theme.greenDeep)
                Text("Backed up \(date.formatted(.relative(presentation: .named)))")
            case .failed(let message):
                Image(systemName: "exclamationmark.icloud.fill").foregroundStyle(Theme.warning)
                Text("\(message). Saved on this iPhone.")
            case .idle:
                Image(systemName: "icloud").foregroundStyle(Theme.muted)
                Text("Ready to sync")
            }
        }
        .font(.subheadline)
        .foregroundStyle(Theme.muted)
    }
}
