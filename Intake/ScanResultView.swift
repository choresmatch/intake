import SwiftUI

struct ScanResultView: View {
    let scan: ScanRecord
    var onPlanReady: (() -> Void)?

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(Entitlement.self) private var entitlement
    @State private var showPaywall = false
    @State private var buildAfterPaywall = false
    @State private var building = false
    @State private var errorText: String?
    @State private var builtTick = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ScoreRing(score: scan.score, label: scan.kind == .face ? "Skin score" : "Balance score")
                    .frame(width: 240, height: 240)
                    .padding(.top, 8)

                Text(scan.headline)
                    .font(.title3)
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                if scan.kind == .body { bodyStats }

                if let palette = scan.palette { ColorPaletteCard(palette: palette) }

                findingsCard

                foodTiles

                if !scan.avoid.isEmpty { avoidRow }

                if let errorText {
                    Text(errorText)
                        .font(.subheadline)
                        .foregroundStyle(Theme.warning)
                        .multilineTextAlignment(.center)
                }

                Button {
                    if entitlement.isPaid { buildPlan() } else { showPaywall = true }
                } label: {
                    HStack(spacing: 10) {
                        if building { ProgressView().tint(Theme.onAccent) }
                        Text(building ? "Building your plan…" : "Build my 7-day plan")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(enabled: !building))
                .disabled(building)
                .sensoryFeedback(.success, trigger: builtTick)

                Text(AIService.disclaimer)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 20)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas.ignoresSafeArea())
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .navigationTitle(scan.kind == .face ? "Skin plan" : "Body plan")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $building) { PlanBuildingView() }
        .sheet(isPresented: $showPaywall, onDismiss: {
            if buildAfterPaywall { buildAfterPaywall = false; buildPlan() }
        }) {
            PaywallSheet(preview: scan) { buildAfterPaywall = true }
        }
    }

    private var bodyStats: some View {
        HStack(spacing: 10) {
            StatTile(value: scan.bodyType ?? "—", label: "Build")
            StatTile(value: scan.dailyCalories.map { "\($0)" } ?? "—", label: "kcal / day")
            StatTile(value: scan.proteinGrams.map { "\($0) g" } ?? "—", label: "Protein")
        }
    }

    private var findingsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel(scan.kind == .face ? "What your skin shows" : "What we noticed")
                .padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(scan.findings.enumerated()), id: \.offset) { index, finding in
                    HStack(spacing: 14) {
                        IconTile(systemName: Self.safeSymbol(finding.icon, fallback: "sparkles"), size: 42,
                                 fill: Theme.petal, tint: Theme.text)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.title)
                                .font(.headline.weight(.medium))
                                .foregroundStyle(Theme.text)
                            Text(finding.advice)
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    if index < scan.findings.count - 1 {
                        Divider().overlay(Theme.hairline).padding(.leading, 70)
                    }
                }
            }
            .card(radius: 26)
        }
    }

    private var foodTiles: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel("Eat more")
                .padding(.leading, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(Array(scan.foods.enumerated()), id: \.offset) { _, food in
                    VStack(spacing: 10) {
                        Image(systemName: Self.safeSymbol(food.icon, fallback: "leaf"))
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(Theme.greenDeep)
                            .frame(width: 48, height: 48)
                            .background(Theme.greenSoft, in: .circle)
                        Text(food.name)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 112)
                    .padding(.horizontal, 4)
                    .card(radius: 22)
                }
            }
        }
    }

    private var avoidRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardLabel("Ease off")
                .padding(.leading, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(scan.avoid, id: \.self) { item in
                        Text(item)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Theme.surfaceSoft, in: .capsule)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func buildPlan() {
        guard store.profile.aiConsent else { errorText = AIError.noConsent.errorDescription; return }
        building = true
        errorText = nil
        Task {
            do {
                let face = scan.kind == .face ? scan : store.latestFace
                let body = scan.kind == .body ? scan : store.latestBody
                let plan = try await AIService.buildPlan(face: face, body: body, goal: body?.goal ?? store.profile.goal, about: store.profile.aboutSummary)
                store.plan = plan
                // Training program too, once they've said bulky or slim (refreshed after a new body scan).
                if store.profile.physique != nil, store.program == nil || scan.kind == .body,
                   let program = try? await AIService.buildProgram(profile: store.profile, body: body, weightKg: store.currentWeight) {
                    store.program = program
                }
                builtTick += 1
                building = false
                router.tab = .plan
                onPlanReady?()
            } catch {
                building = false
                errorText = Self.describe(error)
            }
        }
    }

    static func safeSymbol(_ name: String?, fallback: String) -> String {
        guard let name, UIImage(systemName: name) != nil else { return fallback }
        return name
    }

    /// Friendly wording for network failures; the scan stays saved, so a retry is always safe.
    static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
                return "You're offline. Your scan is saved — reconnect and try again."
            case .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .networkConnectionLost:
                return "Couldn't reach the AI service. Your scan is saved — try again in a moment."
            default:
                return "Couldn't reach the AI service. Your scan is saved — try again."
            }
        }
        return (error as? LocalizedError)?.errorDescription ?? "Couldn't build the plan. Try again."
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.headline.weight(.medium))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .padding(.horizontal, 6)
        .card(radius: 22)
    }
}
