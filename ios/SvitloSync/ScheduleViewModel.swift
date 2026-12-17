import Foundation
import Observation
import UserNotifications
import WidgetKit

@MainActor
@Observable
final class ScheduleViewModel {
    var addresses: [PersonConfig]
    var payload: SchedulesPayload?
    var selectedDay: DayKey = .today
    var includePossible: Bool {
        didSet {
            AddressStore.saveIncludePossible(includePossible)
            WidgetCenter.shared.reloadAllTimelines()
            Task {
                await syncNotifications()
            }
        }
    }
    var isLoading: Bool = false
    var errorMessage: String?

    var notifyBeforeStart: Bool
    var notifyBeforeEnd: Bool
    var notificationStatus: UNAuthorizationStatus = .notDetermined

    init() {
        self.addresses = AddressStore.loadAddresses()
        self.includePossible = AddressStore.loadIncludePossible()
        self.notifyBeforeStart = AddressStore.loadNotifyBeforeStart()
        self.notifyBeforeEnd = AddressStore.loadNotifyBeforeEnd()
        self.payload = ScheduleService.shared.loadCachedPayload()
    }

    var activeDay: DayComparison? {
        guard let payload else { return nil }
        return selectedDay == .today ? payload.today : payload.tomorrow
    }

    var activeWindows: [TimeRange] {
        guard let activeDay else { return [] }
        return activeDay.targetWindows(includePossible: includePossible)
    }

    var totalCommonMinutes: Int {
        guard let activeDay else { return 0 }
        return activeDay.totalTargetMinutes(includePossible: includePossible)
    }

    var isPowerOnNowForBackground: Bool {
        guard !addresses.isEmpty else { return false }
        guard selectedDay == .today,
              let day = payload?.today,
              !day.hasInsufficientSelection,
              day.emergencyNames.isEmpty,
              let cs = day.currentStatus else {
            return false
        }
        return cs.hasPowerNow(includePossible: includePossible)
    }

    func refresh() async {
        addresses = AddressStore.loadAddresses()
        guard !addresses.isEmpty else {
            payload = nil
            errorMessage = nil
            isLoading = false
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        isLoading = true
        errorMessage = nil
        do {
            let fresh = try await ScheduleService.shared.fetchSchedules(for: addresses)
            self.payload = fresh
            WidgetCenter.shared.reloadAllTimelines()
            await syncNotifications()
        } catch {
            self.errorMessage = "Не вдалося оновити"
        }
        isLoading = false
    }

    func addAddress(name: String, cityItem: UkraineCityItem, group: String) {
        guard addresses.count < ScheduleConstants.maxAddresses else { return }
        let autoInclude = addresses.count < 2
        let entry = PersonConfig(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cityItem.name : name.trimmingCharacters(in: .whitespacesAndNewlines),
            city: cityItem.name,
            oblastLabel: cityItem.oblast,
            source: cityItem.source,
            group: group,
            regionLabel: cityItem.source.operatorNameUk,
            includeInCommon: autoInclude
        )
        addresses.append(entry)
        AddressStore.saveAddresses(addresses)
        if let payload {
            self.payload = ScheduleService.shared.recomputePayload(payload, with: addresses)
        }
        WidgetCenter.shared.reloadAllTimelines()
        Task { await refresh() }
    }

    func updateAddress(_ updated: PersonConfig) {
        guard let idx = addresses.firstIndex(where: { $0.id == updated.id }) else { return }
        let old = addresses[idx]
        addresses[idx] = updated
        AddressStore.saveAddresses(addresses)

        if old.source != updated.source || old.group != updated.group {
            if let payload {
                self.payload = ScheduleService.shared.recomputePayload(payload, with: addresses)
            }
            WidgetCenter.shared.reloadAllTimelines()
            Task { await refresh() }
        } else if let payload {
            self.payload = ScheduleService.shared.recomputePayload(payload, with: addresses)
            WidgetCenter.shared.reloadAllTimelines()
            Task { await syncNotifications() }
        }
    }

    func deleteAddress(id: String) {
        addresses.removeAll { $0.id == id }
        AddressStore.saveAddresses(addresses)
        if addresses.isEmpty {
            payload = nil
            errorMessage = nil
        } else if let payload {
            self.payload = ScheduleService.shared.recomputePayload(payload, with: addresses)
        }
        WidgetCenter.shared.reloadAllTimelines()
        Task { await syncNotifications() }
    }

    func toggleIncludeInCommon(id: String) {
        guard let idx = addresses.firstIndex(where: { $0.id == id }) else { return }
        addresses[idx].includeInCommon.toggle()
        AddressStore.saveAddresses(addresses)
        if let payload {
            self.payload = ScheduleService.shared.recomputePayload(payload, with: addresses)
        }
        WidgetCenter.shared.reloadAllTimelines()
        Task { await syncNotifications() }
    }

    // MARK: - Notifications

    func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationStatus = settings.authorizationStatus
    }

    func setNotifyBeforeStart(_ enabled: Bool) async {
        if enabled {
            let granted = await ensureNotificationAuthorization()
            notifyBeforeStart = granted
        } else {
            notifyBeforeStart = false
        }
        AddressStore.saveNotifyBeforeStart(notifyBeforeStart)
        await syncNotifications()
    }

    func setNotifyBeforeEnd(_ enabled: Bool) async {
        if enabled {
            let granted = await ensureNotificationAuthorization()
            notifyBeforeEnd = granted
        } else {
            notifyBeforeEnd = false
        }
        AddressStore.saveNotifyBeforeEnd(notifyBeforeEnd)
        await syncNotifications()
    }

    private func ensureNotificationAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        await refreshNotificationStatus()
        if notificationStatus == .authorized || notificationStatus == .provisional {
            return true
        }
        if notificationStatus == .denied {
            return false
        }
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshNotificationStatus()
            return granted
        } catch {
            return false
        }
    }

    private func syncNotifications() async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        guard (notifyBeforeStart || notifyBeforeEnd), let payload else { return }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ScheduleConstants.kyivTimeZone
        let now = Date()

        for day in [payload.today, payload.tomorrow] {
            guard day.hasAllSchedules, !day.hasInsufficientSelection, day.emergencyNames.isEmpty else {
                continue
            }
            guard let midnight = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: 0) else {
                continue
            }

            let windows = day.targetWindows(includePossible: includePossible)
            let isSingle = day.people.count == 1
            let subjectTitle = isSingle ? "світло" : "спільне світло"

            for window in windows {
                if notifyBeforeStart && window.startMin >= 10 {
                    let triggerDate = midnight.addingTimeInterval(TimeInterval((window.startMin - 10) * 60))
                    if triggerDate > now {
                        let req = makeNotificationRequest(
                            id: "start-\(day.dateStr)-\(window.startMin)",
                            title: "Спільне світло о \(ScheduleFormatter.formatMinutes(window.startMin))",
                            body: isSingle
                                ? "Через 10 хв зʼявиться світло (до \(ScheduleFormatter.formatMinutes(window.endMin)))."
                                : "Через 10 хв \(subjectTitle) буде на всіх позначених адресах до \(ScheduleFormatter.formatMinutes(window.endMin)).",
                            date: triggerDate,
                            calendar: calendar
                        )
                        try? await center.add(req)
                    }
                }

                if notifyBeforeEnd && window.endMin < 1440 && window.durationMinutes >= 30 {
                    let triggerDate = midnight.addingTimeInterval(TimeInterval((window.endMin - 15) * 60))
                    if triggerDate > now {
                        let req = makeNotificationRequest(
                            id: "end-\(day.dateStr)-\(window.endMin)",
                            title: "За 15 хв вимкнення",
                            body: "О \(ScheduleFormatter.formatMinutes(window.endMin)) закінчується \(subjectTitle).",
                            date: triggerDate,
                            calendar: calendar
                        )
                        try? await center.add(req)
                    }
                }
            }
        }
    }

    private func makeNotificationRequest(
        id: String,
        title: String,
        body: String,
        date: Date,
        calendar: Calendar
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
