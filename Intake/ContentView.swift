import SwiftUI

struct ContentView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(AuthManager.self) private var auth
    @Environment(SyncService.self) private var sync
    @Environment(Entitlement.self) private var entitlement

    /// Changes whenever anything that shapes the reminders changes.
    private var reminderKey: String {
        let h = store.habits
        return [
            "\(store.profile.onboarded)", "\(entitlement.isPaid)", "\(h.remindersOn)",
            "\(h.waterRemindersOn)", "\(store.waterGlasses())", "\(store.waterGoal)", h.disabled.sorted().joined(),
            h.times.sorted { $0.key < $1.key }.map { "\($0.key)\($0.value)" }.joined(),
            "\(store.latestScan?.date.timeIntervalSince1970 ?? 0)",
            "\(store.plan?.createdAt.timeIntervalSince1970 ?? 0)", "\(store.checkIns.count)",
            "\(store.program?.createdAt.timeIntervalSince1970 ?? 0)", "\(store.profile.workoutMinutes ?? 0)",
            "\(store.profile.lastPeriodStart?.timeIntervalSince1970 ?? 0)", "\(store.profile.cycleDays)", "\(store.profile.periodDays)",
        ].joined(separator: "|")
    }

    var body: some View {
        @Bindable var router = router
        @Bindable var auth = auth
        Group {
            if store.profile.onboarded && store.profile.aboutCompletedAt == nil {
                AboutYouView()
                    .transition(.opacity)
            } else if store.profile.onboarded {
                TabView(selection: $router.tab) {
                    Tab("Today", image: "tab_today", value: AppTab.today) { TodayView() }
                    Tab("Scan", image: "tab_scan", value: AppTab.scan) { ScanHubView() }
                    Tab("Plan", image: "tab_plan", value: AppTab.plan) { PlanView() }
                    Tab("Progress", image: "tab_progress", value: AppTab.progress) { ProgressScreen() }
                }
                .fullScreenCover(item: $router.activeScan) { kind in
                    ScanFlowView(kind: kind)
                }
                .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(Motion.smooth, value: store.profile.onboarded)
        .animation(Motion.smooth, value: store.profile.aboutCompletedAt)
        .sensoryFeedback(.selection, trigger: router.tab)
        .task(id: reminderKey) { await Reminders.reschedule(store: store) }
        .task(id: auth.user?.id) { await entitlement.refresh(using: sync) }
        .alert("Couldn't sign in", isPresented: $auth.showError) {
            Button("OK") { }
        } message: {
            Text(auth.errorMessage)
        }
    }
}
