import SwiftUI
import UserNotifications

@main
struct IntakeApp: App {
    @State private var store: AppStore
    @State private var router = Router()
    @State private var auth: AuthManager
    @State private var sync: SyncService
    @State private var entitlement = Entitlement()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = AppStore()
        let auth = AuthManager()
        _store = State(initialValue: store)
        _auth = State(initialValue: auth)
        _sync = State(initialValue: SyncService(store: store, auth: auth))
        AIAuth.provider = { await auth.aiToken() }
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .environment(router)
                .environment(auth)
                .environment(sync)
                .environment(entitlement)
                .preferredColorScheme(.light)
                .tint(Theme.greenDeep)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await sync.refresh()
                    await entitlement.refresh(using: sync)
                    await Reminders.reschedule(store: store)
                }
            }
        }
    }
}

enum AppTab: Hashable { case today, scan, plan, progress }

@Observable
final class Router {
    var tab: AppTab = .today
    var activeScan: ScanKind?
}
