import SwiftUI
import StoreKit
import Observation

/// Payment settings. Everything is free until the user taps "Build my 7-day plan".
/// Payment happens on the web (Safari), not through Apple In-App Purchase.
nonisolated enum PaymentConfig {
    /// Your Stripe Payment Link, e.g. "https://buy.stripe.com/abc123".
    /// The app adds `client_reference_id` (the user's account id) and `prefilled_email`,
    /// which the webhook in `server/` uses to unlock the right account.
    /// TEST MODE link (no real money). Swap for the live link before launch.
    static let checkoutURL = "https://buy.stripe.com/test_4gM28q4HT9QEgjpfeNeQM01"

    /// Shown on the paywall, e.g. "€9.99 / month". Must match the price in Stripe.
    static let priceText = "$19.99 / month"

    /// App Store countries (3-letter codes) where the app may show a link to web checkout.
    /// As of late 2026 Apple charges no fee on such links only in the US storefront.
    /// EU storefronts allow it under Apple's EU terms, but Apple charges a commission there.
    /// Other storefronts do not allow it at all, so the paywall shows "not available" there.
    static let webCheckoutStorefronts: Set<String> = ["USA"]
}

/// Whether the signed-in account has paid. Only the server (payment webhook) can grant it;
/// the app reads it and keeps a cached copy so it works offline.
@Observable
final class Entitlement {
    private static let cacheKey = "intake.entitlement.paid"

    private(set) var isPaid: Bool = UserDefaults.standard.bool(forKey: cacheKey)
    private(set) var checking = false

    /// Readable from anywhere (used by reminders).
    nonisolated static var cachedPaid: Bool { UserDefaults.standard.bool(forKey: cacheKey) }

    func refresh(using sync: SyncService) async {
        guard sync.auth.user != nil, sync.isConfigured else { set(false); return }
        checking = true
        defer { checking = false }
        // On a network error keep the cached value rather than locking a paying user out.
        if let active = try? await sync.fetchAccess() { set(active) }
    }

    private func set(_ value: Bool) {
        isPaid = value
        UserDefaults.standard.set(value, forKey: Self.cacheKey)
    }

    /// The web checkout link for this user, or nil when it can't be shown here.
    static func checkoutURL(for user: AuthManager.User) async -> URL? {
        guard !PaymentConfig.checkoutURL.isEmpty,
              let country = await Storefront.current?.countryCode,
              PaymentConfig.webCheckoutStorefronts.contains(country),
              var parts = URLComponents(string: PaymentConfig.checkoutURL) else { return nil }
        var items = parts.queryItems ?? []
        items.append(URLQueryItem(name: "client_reference_id", value: user.id))
        if !user.email.isEmpty { items.append(URLQueryItem(name: "prefilled_email", value: user.email)) }
        parts.queryItems = items
        return parts.url
    }
}

/// Shown when an unpaid user taps "Build my 7-day plan" (or opens a locked plan).
struct PaywallSheet: View {
    /// The scan they just did, for the blurred preview of their week.
    var preview: ScanRecord? = nil
    var onUnlocked: () -> Void = {}

    @Environment(Entitlement.self) private var entitlement
    @Environment(AuthManager.self) private var auth
    @Environment(SyncService.self) private var sync
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    @State private var checkout: URL?
    @State private var resolving = true
    @State private var note: String?

    private let perks: [(String, String)] = [
        ("fork.knife", "Your personal 7-day meal plan, built from your scan"),
        ("sunrise", "Daily essentials: morning, day and night, with the why behind each"),
        ("dumbbell", "A gym program for your goal: bulky or slim, with reminders"),
        ("arrow.triangle.2.circlepath", "Swap any meal you don't like"),
        ("wand.and.stars", "A weekly check-in that adapts next week to you"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                IconTile(systemName: "lock.open", size: 72, fill: Theme.petal, tint: Theme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)

                Text("Unlock your 7-day plan")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity)

                if let preview { PlanTeaser(scan: preview) }

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(perks, id: \.1) { icon, text in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: icon)
                                .foregroundStyle(Theme.greenDeep)
                                .frame(width: 24)
                            Text(text)
                                .foregroundStyle(Theme.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(18)
                .card(radius: 26)

                if !PaymentConfig.priceText.isEmpty {
                    Text(PaymentConfig.priceText)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity)
                }
                Text("No free trial. No refunds once your plan is unlocked.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)

                action

                VStack(spacing: 6) {
                    Text("Renews automatically every month\(PaymentConfig.priceText.isEmpty ? "" : " at \(PaymentConfig.priceText)") until you cancel. Cancel anytime in Profile → Manage subscription.")
                    HStack(spacing: 16) {
                        Link("Terms of Use", destination: AppConfig.termsURL)
                        Link("Privacy Policy", destination: AppConfig.privacyURL)
                    }
                    .tint(Theme.greenDeep)
                }
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

                if let note {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(Theme.warning)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .task(id: auth.user?.id) { await resolveCheckout() }
        // Coming back from Safari: check whether the payment went through.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await recheck(quiet: true) } }
        }
        .onChange(of: entitlement.isPaid) { _, paid in
            if paid { onUnlocked(); dismiss() }
        }
    }

    @ViewBuilder private var action: some View {
        if auth.user == nil {
            Text("Sign in first, so your plan is tied to your account on every device.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            SignInButtons()
        } else if resolving {
            ProgressView().frame(maxWidth: .infinity)
        } else if let checkout {
            Button("Continue to secure checkout") { openURL(checkout) }
                .buttonStyle(PrimaryButtonStyle())
            Text("You'll pay on our website in Safari, then come back here.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            Button(entitlement.checking ? "Checking…" : "I've paid — unlock my plan") {
                Task { await recheck(quiet: false) }
            }
            .buttonStyle(SoftButtonStyle())
            .disabled(entitlement.checking)
        } else {
            Text("Checkout isn't available in your region yet.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    private func resolveCheckout() async {
        resolving = true
        if let user = auth.user {
            checkout = await Entitlement.checkoutURL(for: user)
            await entitlement.refresh(using: sync)
        }
        resolving = false
    }

    private func recheck(quiet: Bool) async {
        await entitlement.refresh(using: sync)
        if !entitlement.isPaid && !quiet {
            note = "We haven't received your payment yet. It can take a minute — try again shortly."
        }
    }
}

/// Day 1 readable, days 2-7 blurred: shows the plan is real and theirs before they pay.
struct PlanTeaser: View {
    let scan: ScanRecord

    private var foods: String {
        scan.foods.prefix(4).map(\.name).joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardLabel("Your week, built from this scan")
            VStack(alignment: .leading, spacing: 6) {
                Text("Day 1")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.greenDeep)
                Text("Morning: olive oil on waking, raw pumpkin seeds, overnight chia")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                if !foods.isEmpty {
                    Text("Meals built around \(foods)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                }
                if let kcal = scan.dailyCalories {
                    Text("\(kcal) kcal a day\(scan.proteinGrams.map { " · \($0) g protein" } ?? "")")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                ForEach(2...7, id: \.self) { day in
                    HStack {
                        Text("Day \(day)").font(.caption.weight(.semibold))
                        Text("Breakfast, lunch, snack and dinner with today's booster")
                            .font(.subheadline)
                            .redacted(reason: .placeholder)
                    }
                    .foregroundStyle(Theme.text)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .blur(radius: 3)
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
            .overlay {
                Label("Unlock to see all 7 days", systemImage: "lock.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.canvas)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.text, in: .capsule)
            }
        }
    }
}

/// Shown in the Plan tab when a plan exists but the account is no longer paid.
struct LockedPlanView: View {
    @State private var showPaywall = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            IconTile(systemName: "lock", size: 84, fill: Theme.petal, tint: Theme.text)
            Text("Your plan is locked")
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(Theme.text)
            Text("Unlock to see your 7 days, your daily essentials and weekly check-ins.")
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button("Unlock my plan") { showPaywall = true }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 8)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $showPaywall) { PaywallSheet() }
    }
}
