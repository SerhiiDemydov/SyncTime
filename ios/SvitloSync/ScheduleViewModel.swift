import Foundation
import Observation
import UserNotifications
import WidgetKit

@MainActor
@Observable
final class ScheduleViewModel {
    var payload: SchedulesPayload?
    var selectedDay: DayKey = .today
    var includePossible: Bool = false
    var isLoading: Bool = false
    var errorMessage: String?
    var notificationsEnabled: Bool = false

    private let notificationPrefKey = "svitlosync.notificationsEnabled"

    init() {
        self.payload = ScheduleService.shared.loadCachedPayload()
        self.notificationsEnabled = UserDefaults.standard.bool(forKey: notificationPrefKey)
    }

    var activeDay: DayComparison? {
        guard let payload else { return nil }
        return selectedDay == .today ? payload.today : payload.tomorrow
    }

    var activeWindows: [TimeRange] {
        guard let activeDay else { return [] }
        return includePossible ? activeDay.includingPossibleOn : activeDay.guaranteedOn
    }

    var totalCommonMinutes: Int {
        guard let activeDay else { return 0 }
        return includePossible ? activeDay.totalIncludingPossibleMinutes : activeDay.totalGuaranteedMinutes
    }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        do {
            let fresh = try await ScheduleService.shared.fetchSchedules()
            self.payload = fresh
            WidgetCenter.shared.reloadAllTimelines()
            if notificationsEnabled {
                await scheduleLocalReminders(for: fresh)
            }
        } catch {
            self.errorMessage = "Не вдалося оновити графіки: \(error.localizedDescription)"
        }
        isLoading = false
    }

    func toggleNotifications(_ enabled: Bool) async {
        if enabled {
            let center = UNUserNotificationCenter.current()
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                notificationsEnabled = granted
                UserDefaults.standard.set(granted, forKey: notificationPrefKey)
                if granted, let payload {
                    await scheduleLocalReminders(for: payload)
                }
            } catch {
                notificationsEnabled = false
                UserDefaults.standard.set(false, forKey: notificationPrefKey)
            }
        } else {
            notificationsEnabled = false
            UserDefaults.standard.set(false, forKey: notificationPrefKey)
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        }
    }

    private func scheduleLocalReminders(for payload: SchedulesPayload) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ScheduleConstants.kyivTimeZone
        let now = Date()

        let days: [DayComparison] = [payload.today, payload.tomorrow]
        for day in days {
            guard day.hasAllSchedules else { continue }
            let parser = DateFormatter()
            parser.calendar = calendar
            parser.timeZone = ScheduleConstants.kyivTimeZone
            parser.dateFormat = "yyyy-MM-dd"
            guard let midnight = parser.date(from: day.dateStr) else { continue }

            for window in day.guaranteedOn {
                // Notify 10 minutes before common power starts
                if window.startMin > 10 {
                    let triggerDate = midnight.addingTimeInterval(TimeInterval((window.startMin - 10) * 60))
                    if triggerDate > now {
                        await addNotification(
                            id: "common-start-\(day.dateStr)-\(window.startMin)",
                            title: "Незабаром спільне світло",
                            body: "О \(ScheduleFormatter.formatMinutes(window.startMin)) світло зʼявиться на Практична, 1 та Речинського, 25 (до \(ScheduleFormatter.formatMinutes(window.endMin))).",
                            date: triggerDate,
                            calendar: calendar
                        )
                    }
                }

                // Notify 15 minutes before common power ends
                if window.endMin < 1440 && window.durationMinutes >= 30 {
                    let triggerDate = midnight.addingTimeInterval(TimeInterval((window.endMin - 15) * 60))
                    if triggerDate > now {
                        await addNotification(
                            id: "common-end-\(day.dateStr)-\(window.endMin)",
                            title: "За 15 хв вимкнення",
                            body: "О \(ScheduleFormatter.formatMinutes(window.endMin)) закінчується спільне світло (Практична, 1 + Речинського, 25).",
                            date: triggerDate,
                            calendar: calendar
                        )
                    }
                }
            }
        }
    }

    private func addNotification(
        id: String,
        title: String,
        body: String,
        date: Date,
        calendar: Calendar
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
