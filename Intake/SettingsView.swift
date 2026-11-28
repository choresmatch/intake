import SwiftUI

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(SyncService.self) private var sync
    @Environment(Entitlement.self) private var entitlement
    @Environment(\.openURL) private var openURL
    @State private var openingPortal = false
    @State private var portalError: String?
    @Environment(\.dismiss) private var dismiss
    @State private var confirmErase = false
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var accountError: String?

    var body: some View {
        @Bindable var store = store
        @Bindable var auth = auth
        NavigationStack {
            Form {
                accountSection

                Section("You") {
                    TextField("First name", text: $store.profile.name)
                    Picker("Goal", selection: $store.profile.goal) {
                        ForEach(BodyGoal.allCases) { Text($0.title).tag($0) }
                    }
                    if store.profile.goal != .maintain {
                        Stepper("Target: \(Int(store.profile.targetChangeKg)) kg", value: $store.profile.targetChangeKg, in: 1...40)
                    }
                    Button("Retake about you") {
                        dismiss()
                        var p = store.profile
                        p.aboutCompletedAt = nil
                        store.profile = p
                    }
                }

                Section {
                    Toggle("Allow AI analysis", isOn: $store.profile.aiConsent)
                } header: {
                    Text("AI & privacy")
                } footer: {
                    Text("When on, scan photos, your goal, weight and height are sent through Intake's server and OpenRouter to Google Gemini (Anthropic Claude or OpenAI as fallback) to analyse them and build plans. When off, nothing is sent and scans are paused. If you sign in, your data is also backed up privately to your Intake account.")
                }

                Section {
                    Link("Google privacy policy", destination: URL(string: "https://policies.google.com/privacy")!)
                    Link("OpenRouter privacy policy", destination: URL(string: "https://openrouter.ai/privacy")!)
                    Link("Anthropic privacy policy", destination: URL(string: "https://www.anthropic.com/legal/privacy")!)
                    Link("OpenAI privacy policy", destination: URL(string: "https://openai.com/policies/privacy-policy")!)
                }

                Section {
                    Text(AIService.disclaimer)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }

                if entitlement.isPaid {
                    Section {
                        Button(openingPortal ? "Opening…" : "Manage subscription") {
                            openingPortal = true
                            portalError = nil
                            Task {
                                if let url = try? await sync.billingPortalURL() { openURL(url) }
                                else { portalError = "Couldn't open your subscription. Try again in a moment." }
                                openingPortal = false
                            }
                        }
                        .disabled(openingPortal)
                    } footer: {
                        Text(portalError ?? "Cancel or update your card on our secure Stripe page. You keep access until the end of the paid month.")
                    }
                }

                Section("About") {
                    Link("Privacy Policy", destination: AppConfig.privacyURL)
                    Link("Terms of Use", destination: AppConfig.termsURL)
                    Link("Help & Support", destination: AppConfig.supportURL)
                }
                .tint(Theme.text)

                Section {
                    Button("Erase all data", role: .destructive) { confirmErase = true }
                } footer: {
                    if auth.user != nil {
                        Text("Erases scans, plans and weigh-ins here and in your account.")
                    }
                }

                if auth.user != nil {
                    Section {
                        Button("Delete account", role: .destructive) { confirmDelete = true }
                            .disabled(sync.isWorking)
                    } footer: {
                        Text("Permanently deletes your Intake account data and photos from the cloud and from this iPhone.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas.ignoresSafeArea())
            .listRowBackground(Theme.surface)
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Erase all scans, plans and weights?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase everything", role: .destructive) {
                    store.eraseAll()
                    dismiss()
                }
            }
            .confirmationDialog("Sign out of Intake?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    Task {
                        if await sync.signOut() {
                            dismiss()
                        } else {
                            accountError = "Your latest changes couldn't be backed up, so you're still signed in. Check your connection and try again."
                        }
                    }
                }
            } message: {
                Text("Your data stays in your account and comes back when you sign in again. It will be removed from this iPhone.")
            }
            .alert("Delete your account?", isPresented: $confirmDelete) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    Task {
                        if await sync.deleteAccount() {
                            dismiss()
                        } else {
                            accountError = "Your account couldn't be deleted right now. Nothing was removed. Check your connection and try again."
                        }
                    }
                }
            } message: {
                Text("This permanently deletes your profile, scans, photos, meal plan and weigh-ins from the cloud and from this iPhone. This can't be undone.")
            }
            .alert("Something went wrong", isPresented: Binding(get: { accountError != nil }, set: { if !$0 { accountError = nil } })) {
                Button("OK") { }
            } message: {
                Text(accountError ?? "")
            }
            .alert("Couldn't sign in", isPresented: $auth.showError) {
                Button("OK") { }
            } message: {
                Text(auth.errorMessage)
            }
        }
    }

    @ViewBuilder
    private var accountSection: some View {
        if let user = auth.user {
            Section {
                HStack(spacing: 14) {
                    Text(initials(for: user))
                        .font(.headline)
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 44, height: 44)
                        .background(Theme.green, in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.name ?? "Signed in")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.text)
                        if !user.email.isEmpty {
                            Text(user.email)
                                .font(.footnote)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
                .padding(.vertical, 4)

                HStack {
                    SyncStatusLabel()
                    Spacer()
                    Button("Sync now") { Task { await sync.syncNow() } }
                        .font(.subheadline.weight(.semibold))
                        .disabled(sync.isWorking)
                }

                Button("Sign out") { confirmSignOut = true }
                    .foregroundStyle(Theme.text)
                    .disabled(sync.isWorking)
            } header: {
                Text("Account")
            }
        } else {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Back up your scans, photos, plan and weigh-ins, and keep them on every iPhone you use.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    SignInButtons()
                }
                .padding(.vertical, 6)
            } header: {
                Text("Account")
            }
        }
    }

    private func initials(for user: AuthManager.User) -> String {
        let source = user.name ?? user.email
        let letters = source.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "•" : String(letters).uppercased()
    }
}
