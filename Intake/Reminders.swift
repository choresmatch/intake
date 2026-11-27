import Foundation
import UserNotifications

/// Local notifications: one repeating reminder per ritual, plus the weekly re-scan and check-in nudges.
enum Reminders {
    private static let prefix = "intake."

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Asks once; returns whether notifications are allowed.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    /// Replaces every Intake reminder with the current set.
    static func reschedule(store: AppStore) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)

        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return
        }

        // Water: every 2 hours, 9:00-21:00, for the rest of today and tomorrow. Free for everyone.
        // Rescheduled whenever a glass is logged, so today's reminders stop once the goal is reached.
        if store.profile.onboarded, store.habits.waterRemindersOn {
            let cal = Calendar.current
            let goal = store.waterGoal
            for offset in 0...1 {
                guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: .now)) else { continue }
                let had = offset == 0 ? store.waterGlasses() : 0
                if had >= goal { continue }
                for hour in stride(from: 9, through: 21, by: 2) {
                    guard let fire = cal.date(byAdding: .hour, value: hour, to: day), fire > .now else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "Time for a glass of water"
                    content.body = offset == 0
                        ? "\(had) of \(goal) glasses so far today. Hydrated skin starts here."
                        : "Aim for \(goal) glasses today. Hydrated skin starts here."
                    content.sound = .default
                    content.threadIdentifier = "water"
                    let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    try? await center.add(UNNotificationRequest(identifier: "\(prefix)water.\(offset).\(hour)", content: content,
                                                                trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
                }
            }
        }

        guard store.profile.onboarded, store.habits.remindersOn, Entitlement.cachedPaid else { return }

        for ritual in RitualCatalog.all where store.isEnabled(ritual) && !ritual.trainingOnly && !ritual.periodOnly {
            let minutes = store.minutes(for: ritual)
            let content = UNMutableNotificationContent()
            content.title = ritual.title
            content.body = ritual.amount
            content.sound = .default
            content.threadIdentifier = "rituals"
            let weekdays: [Int?] = ritual.weekdays.map { $0.sorted().map { Optional($0) } } ?? [nil]
            for weekday in weekdays {
                var c = DateComponents()
                c.hour = minutes / 60
                c.minute = minutes % 60
                c.weekday = weekday
                let id = "\(prefix)ritual.\(ritual.id).\(weekday.map(String.init) ?? "daily")"
                try? await center.add(UNNotificationRequest(identifier: id, content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: true)))
            }
        }

        // Period items: one-off reminders for the coming days, refreshed every time the app opens.
        let cal = Calendar.current
        for offset in 0..<10 {
            guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: .now)) else { continue }
            for ritual in store.rituals(on: day) where ritual.periodOnly {
                let minutes = store.minutes(for: ritual)
                guard let fire = cal.date(byAdding: .minute, value: minutes, to: day), fire > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = ritual.title
                content.body = ritual.amount
                content.sound = .default
                content.threadIdentifier = "period"
                let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                try? await center.add(UNNotificationRequest(identifier: "\(prefix)period.\(ritual.id).\(Habits.key(for: day))", content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
            }
        }
        if let next = store.profile.nextPeriodStart,
           let eve = cal.date(byAdding: .hour, value: -4, to: next), eve > .now {
            let content = UNMutableNotificationContent()
            content.title = "Your period is due tomorrow"
            content.body = "Get a steak and pomegranates in. Your plan switches to period mode tomorrow."
            content.sound = .default
            let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: eve)
            try? await center.add(UNNotificationRequest(identifier: "\(prefix)period.headsup", content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
        }

        if let program = store.program {
            let minutes = store.profile.workoutMinutes ?? 18 * 60
            for session in program.sessions {
                let content = UNMutableNotificationContent()
                content.title = "Training: \(session.title)"
                content.body = "\(session.exercises.count) exercises, about \(session.minutes) min. Beat last week's numbers."
                content.sound = .default
                content.threadIdentifier = "training"
                var c = DateComponents()
                c.hour = minutes / 60
                c.minute = minutes % 60
                c.weekday = session.weekday
                try? await center.add(UNNotificationRequest(identifier: "\(prefix)workout.\(session.weekday)", content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: true)))
            }
        }

        if let due = store.nextScanDue {
            let content = UNMutableNotificationContent()
            content.title = "Your monthly scan is ready"
            content.body = "A month of work. Scan again and see your before and after."
            content.sound = .default
            await addOnce(id: "\(prefix)rescan", content: content, at: nextMorning(onOrAfter: due), center: center)
        }

        if let due = store.checkInDueDate, !store.checkIns.contains(where: { $0.date >= (store.plan?.createdAt ?? .distantFuture) }) {
            let content = UNMutableNotificationContent()
            content.title = "Your week is done"
            content.body = "Answer 5 quick questions and Intake will adapt next week's plan to you."
            content.sound = .default
            var c = Calendar.current.dateComponents([.year, .month, .day], from: due)
            c.hour = 19
            let date = Calendar.current.date(from: c) ?? due
            await addOnce(id: "\(prefix)checkin", content: content, at: date, center: center)
        }
    }

    private static func addOnce(id: String, content: UNNotificationContent, at date: Date, center: UNUserNotificationCenter) async {
        // Already overdue: remind tomorrow at the same hour instead of never.
        var fire = date
        if fire <= .now { fire = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now }
        let c = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        try? await center.add(UNNotificationRequest(identifier: id, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: c, repeats: false)))
    }

    private static func nextMorning(onOrAfter date: Date) -> Date {
        var c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        c.hour = 10
        c.minute = 0
        return Calendar.current.date(from: c) ?? date
    }
}

/// Shows reminders as banners even while the app is open.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
