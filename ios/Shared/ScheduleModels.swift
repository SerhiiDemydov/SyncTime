import Foundation

public struct PersonConfig: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var city: String
    public var oblastLabel: String
    public var source: OutageSource
    public var group: String
    public var regionLabel: String
    public var includeInCommon: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        city: String,
        oblastLabel: String,
        source: OutageSource,
        group: String,
        regionLabel: String,
        includeInCommon: Bool
    ) {
        self.id = id
        self.name = name
        self.city = city
        self.oblastLabel = oblastLabel
        self.source = source
        self.group = group
        self.regionLabel = regionLabel
        self.includeInCommon = includeInCommon
    }
}

public enum ScheduleConstants {
    public static let kyivTimeZone = TimeZone(identifier: "Europe/Kyiv")!
    public static let appGroupID = "group.com.svitlosync.app"
    public static let maxAddresses = 8
}

public enum AddressStore {
    private static let addressesKey = "svitlosync.addresses.v2"
    private static let includePossibleKey = "svitlosync.includePossible.v2"
    private static let notifyBeforeStartKey = "svitlosync.notifyBeforeStart.v2"
    private static let notifyBeforeEndKey = "svitlosync.notifyBeforeEnd.v2"

    public static func sharedDefaults() -> UserDefaults {
        UserDefaults(suiteName: ScheduleConstants.appGroupID) ?? .standard
    }

    public static func loadAddresses() -> [PersonConfig] {
        let store = sharedDefaults()
        guard let data = store.data(forKey: addressesKey),
              let decoded = try? JSONDecoder().decode([PersonConfig].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(ScheduleConstants.maxAddresses))
    }

    public static func saveAddresses(_ addresses: [PersonConfig]) {
        let trimmed = Array(addresses.prefix(ScheduleConstants.maxAddresses))
        guard let data = try? JSONEncoder().encode(trimmed) else { return }
        sharedDefaults().set(data, forKey: addressesKey)
    }

    public static func loadIncludePossible() -> Bool {
        sharedDefaults().bool(forKey: includePossibleKey)
    }

    public static func saveIncludePossible(_ value: Bool) {
        sharedDefaults().set(value, forKey: includePossibleKey)
    }

    public static func loadNotifyBeforeStart() -> Bool {
        sharedDefaults().bool(forKey: notifyBeforeStartKey)
    }

    public static func saveNotifyBeforeStart(_ value: Bool) {
        sharedDefaults().set(value, forKey: notifyBeforeStartKey)
    }

    public static func loadNotifyBeforeEnd() -> Bool {
        sharedDefaults().bool(forKey: notifyBeforeEndKey)
    }

    public static func saveNotifyBeforeEnd(_ value: Bool) {
        sharedDefaults().set(value, forKey: notifyBeforeEndKey)
    }
}

public enum SlotState: String, Codable, Hashable, Sendable {
    case on
    case possible
    case off
    case unknown

    public var labelUk: String {
        switch self {
        case .on: return "Світло є"
        case .possible: return "Можливе відключення"
        case .off: return "Відключення"
        case .unknown: return "Даних немає"
        }
    }
}

public enum DayKey: String, Codable, CaseIterable, Identifiable, Sendable {
    case today
    case tomorrow

    public var id: String { rawValue }

    public var titleUk: String {
        switch self {
        case .today: return "Сьогодні"
        case .tomorrow: return "Завтра"
        }
    }
}

public enum ScheduleStatus: String, Codable, Sendable {
    case scheduleApplies = "ScheduleApplies"
    case waitingForSchedule = "WaitingForSchedule"
    case emergencyShutdowns = "EmergencyShutdowns"
    case missing = "Missing"
}

public struct TimeRange: Identifiable, Codable, Hashable, Sendable {
    public let startMin: Int
    public let endMin: Int
    public let state: SlotState

    public var id: String { "\(startMin)-\(endMin)-\(state.rawValue)" }
    public var durationMinutes: Int { max(0, endMin - startMin) }

    public var formattedInterval: String {
        "\(ScheduleFormatter.formatMinutes(startMin))–\(ScheduleFormatter.formatMinutes(endMin))"
    }

    public var formattedDuration: String {
        ScheduleFormatter.formatDurationUk(durationMinutes)
    }
}

public struct PersonDaySchedule: Identifiable, Codable, Sendable {
    public let person: PersonConfig
    public let dateStr: String
    public let status: ScheduleStatus
    public let updatedOn: String?
    public let segments: [TimeRange]
    public let onRanges: [TimeRange]
    public let offRanges: [TimeRange]
    public let possibleRanges: [TimeRange]
    public let totalOnMinutes: Int
    public let totalPossibleMinutes: Int
    public let totalOffMinutes: Int

    public var id: String { "\(person.id)-\(dateStr)" }

    public func halfHourOnMask(includePossible: Bool) -> [Bool] {
        let mins = ScheduleEngine.expandSegmentsToMinutes(segments)
        return (0..<48).map { idx in
            let sample = mins[min(1439, idx * 30 + 15)]
            return sample == .on || (includePossible && sample == .possible)
        }
    }
}

public struct PersonCurrentState: Identifiable, Codable, Sendable {
    public let id: String
    public let name: String
    public let group: String
    public let state: SlotState
    public let nextChangeMin: Int?
    public let nextChangeState: SlotState?
}

public struct CurrentStatusSummary: Codable, Sendable {
    public let nowMin: Int
    public let nowFormatted: String
    public let allHavePowerNow: Bool
    public let allHavePowerOrPossibleNow: Bool
    public let perPersonNow: [PersonCurrentState]
    public let activeWindow: TimeRange?
    public let activeWindowIncludingPossible: TimeRange?
    public let nextCommonWindow: TimeRange?
    public let nextCommonWindowIncludingPossible: TimeRange?

    public func hasPowerNow(includePossible: Bool) -> Bool {
        includePossible ? allHavePowerOrPossibleNow : allHavePowerNow
    }

    public func currentWindow(includePossible: Bool) -> TimeRange? {
        includePossible ? activeWindowIncludingPossible : activeWindow
    }

    public func nextWindow(includePossible: Bool) -> TimeRange? {
        includePossible ? nextCommonWindowIncludingPossible : nextCommonWindow
    }
}

public struct DayComparison: Codable, Sendable {
    public let dayKey: DayKey
    public let dateStr: String
    public let dateLabel: String
    public let fullDateLabelUk: String
    public let people: [PersonDaySchedule]
    public let selectedCount: Int
    public let hasInsufficientSelection: Bool
    public let hasAllSchedules: Bool
    public let waitingNames: [String]
    public let emergencyNames: [String]
    public let commonTimeline: [TimeRange]
    public let guaranteedOn: [TimeRange]
    public let includingPossibleOn: [TimeRange]
    public let possibleOnlyExtensions: [TimeRange]
    public let totalGuaranteedMinutes: Int
    public let totalIncludingPossibleMinutes: Int
    public let currentStatus: CurrentStatusSummary?

    public func commonHalfHourMask(includePossible: Bool) -> [Bool] {
        guard !hasInsufficientSelection, emergencyNames.isEmpty else {
            return Array(repeating: false, count: 48)
        }
        let mins = ScheduleEngine.expandSegmentsToMinutes(commonTimeline)
        return (0..<48).map { idx in
            let sample = mins[min(1439, idx * 30 + 15)]
            return sample == .on || (includePossible && sample == .possible)
        }
    }

    public func targetWindows(includePossible: Bool) -> [TimeRange] {
        guard !hasInsufficientSelection, emergencyNames.isEmpty else { return [] }
        return includePossible ? includingPossibleOn : guaranteedOn
    }

    public func totalTargetMinutes(includePossible: Bool) -> Int {
        guard !hasInsufficientSelection, emergencyNames.isEmpty else { return 0 }
        return includePossible ? totalIncludingPossibleMinutes : totalGuaranteedMinutes
    }
}

public struct SchedulesPayload: Codable, Sendable {
    public let fetchedAt: Date
    public let kyivTodayStr: String
    public let kyivTomorrowStr: String
    public let today: DayComparison
    public let tomorrow: DayComparison
}

public enum ScheduleFormatter {
    public static func formatMinutes(_ totalMin: Int) -> String {
        let clamped = max(0, min(1440, totalMin))
        let hours = clamped / 60
        let mins = clamped % 60
        return String(format: "%02d:%02d", hours, mins)
    }

    public static func formatDurationUk(_ totalMin: Int) -> String {
        let mins = max(0, totalMin)
        let h = mins / 60
        let m = mins % 60
        if h == 0 { return "\(m) хв" }
        if m == 0 { return "\(h) год" }
        return "\(h) год \(m) хв"
    }

    public static func kyivDateParts(from date: Date = Date()) -> (dateStr: String, nowMin: Int, nowFormatted: String) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ScheduleConstants.kyivTimeZone
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0

        let dateStr = String(format: "%04d-%02d-%02d", year, month, day)
        let nowMin = hour * 60 + minute
        let nowFormatted = String(format: "%02d:%02d", hour, minute)
        return (dateStr, nowMin, nowFormatted)
    }

    public static func kyivTargetDate(dateStr: String, minutes: Int) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = ScheduleConstants.kyivTimeZone
        let parser = DateFormatter()
        parser.calendar = calendar
        parser.timeZone = ScheduleConstants.kyivTimeZone
        parser.dateFormat = "yyyy-MM-dd"
        guard let midnight = parser.date(from: dateStr) else { return nil }
        return midnight.addingTimeInterval(TimeInterval(minutes * 60))
    }

    public static func addDays(to dateStr: String, days: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        guard let baseDate = formatter.date(from: dateStr) else { return dateStr }
        let shifted = Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: baseDate) ?? baseDate
        return formatter.string(from: shifted)
    }

    public static func formatDateLabelUk(_ dateStr: String) -> String {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: dateStr) else { return dateStr }

        let weekdayFmt = DateFormatter()
        weekdayFmt.locale = Locale(identifier: "uk_UA")
        weekdayFmt.timeZone = TimeZone(secondsFromGMT: 0)
        weekdayFmt.dateFormat = "EE"

        let displayFmt = DateFormatter()
        displayFmt.timeZone = TimeZone(secondsFromGMT: 0)
        displayFmt.dateFormat = "dd.MM.yyyy"

        return "\(displayFmt.string(from: date)) (\(weekdayFmt.string(from: date).lowercased()))"
    }

    public static func formatFullWeekdayDateUk(_ dateStr: String) -> String {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: dateStr) else { return dateStr }

        let weekdayFmt = DateFormatter()
        weekdayFmt.locale = Locale(identifier: "uk_UA")
        weekdayFmt.timeZone = TimeZone(secondsFromGMT: 0)
        weekdayFmt.dateFormat = "EEEE"

        let dayMonthFmt = DateFormatter()
        dayMonthFmt.locale = Locale(identifier: "uk_UA")
        dayMonthFmt.timeZone = TimeZone(secondsFromGMT: 0)
        dayMonthFmt.dateFormat = "d MMMM"

        let weekday = weekdayFmt.string(from: date)
        let capitalizedWeekday = weekday.prefix(1).uppercased() + weekday.dropFirst()
        return "\(capitalizedWeekday), \(dayMonthFmt.string(from: date).lowercased())"
    }

    public static func epochSecToKyivDateStr(_ sec: TimeInterval) -> String {
        let date = Date(timeIntervalSince1970: sec)
        return kyivDateParts(from: date).dateStr
    }
}

public enum ScheduleEngine {
    public static func compressMinuteStates(_ minutes: [SlotState]) -> [TimeRange] {
        guard !minutes.isEmpty else { return [] }
        var ranges: [TimeRange] = []
        var startMin = 0
        var current = minutes[0]
        for i in 1..<minutes.count {
            if minutes[i] != current {
                ranges.append(TimeRange(startMin: startMin, endMin: i, state: current))
                startMin = i
                current = minutes[i]
            }
        }
        ranges.append(TimeRange(startMin: startMin, endMin: minutes.count, state: current))
        return ranges
    }

    public static func expandSegmentsToMinutes(_ segments: [TimeRange]) -> [SlotState] {
        var arr = Array(repeating: SlotState.unknown, count: 1440)
        for seg in segments {
            let start = max(0, min(1440, seg.startMin))
            let end = max(0, min(1440, seg.endMin))
            guard start < end else { continue }
            for m in start..<end {
                arr[m] = seg.state
            }
        }
        return arr
    }

    public static func buildPersonSchedule(
        person: PersonConfig,
        dateStr: String,
        status: ScheduleStatus,
        updatedOn: String?,
        minutes: [SlotState]
    ) -> PersonDaySchedule {
        let segments = compressMinuteStates(minutes)
        let onRanges = segments.filter { $0.state == .on }
        let offRanges = segments.filter { $0.state == .off }
        let possibleRanges = segments.filter { $0.state == .possible }

        return PersonDaySchedule(
            person: person,
            dateStr: dateStr,
            status: status,
            updatedOn: updatedOn,
            segments: segments,
            onRanges: onRanges,
            offRanges: offRanges,
            possibleRanges: possibleRanges,
            totalOnMinutes: onRanges.reduce(0) { $0 + $1.durationMinutes },
            totalPossibleMinutes: possibleRanges.reduce(0) { $0 + $1.durationMinutes },
            totalOffMinutes: offRanges.reduce(0) { $0 + $1.durationMinutes }
        )
    }

    private static func combineStatesAtMinute(_ states: [SlotState]) -> SlotState {
        if states.isEmpty { return .unknown }
        if states.contains(.off) { return .off }
        if states.contains(.unknown) { return .unknown }
        if states.contains(.possible) { return .possible }
        return .on
    }

    private static func findNextChange(
        in minutes: [SlotState],
        nowMin: Int,
        currentState: SlotState
    ) -> (nextMin: Int?, nextState: SlotState?) {
        guard nowMin + 1 < 1440 else { return (nil, nil) }
        for m in (nowMin + 1)..<1440 {
            if minutes[m] != currentState {
                return (m, minutes[m])
            }
        }
        return (nil, nil)
    }

    public static func compareDaySchedules(
        dayKey: DayKey,
        dateStr: String,
        peopleSchedules: [PersonDaySchedule],
        nowInfo: (nowMin: Int, nowFormatted: String)? = nil
    ) -> DayComparison {
        let isSingleMode = peopleSchedules.count == 1
        let selectedSchedules = peopleSchedules.filter { $0.person.includeInCommon }
        let targetSchedules = isSingleMode ? peopleSchedules : selectedSchedules
        let hasInsufficientSelection = peopleSchedules.count >= 2 && selectedSchedules.count < 2

        let waitingNames = targetSchedules
            .filter { $0.status == .waitingForSchedule || $0.status == .missing }
            .map { $0.person.name }
        let emergencyNames = targetSchedules
            .filter { $0.status == .emergencyShutdowns }
            .map { $0.person.city }
        let hasAllSchedules = !targetSchedules.isEmpty
            && !hasInsufficientSelection
            && waitingNames.isEmpty
            && emergencyNames.isEmpty

        let perPersonMinutes = peopleSchedules.map { expandSegmentsToMinutes($0.segments) }
        let commonPersonMinutes = targetSchedules.map { expandSegmentsToMinutes($0.segments) }

        var combinedMinutes = Array(repeating: SlotState.unknown, count: 1440)
        var strictMinutes = Array(repeating: SlotState.off, count: 1440)
        var optimisticMinutes = Array(repeating: SlotState.off, count: 1440)

        if !hasInsufficientSelection && emergencyNames.isEmpty && !commonPersonMinutes.isEmpty {
            for m in 0..<1440 {
                let states = commonPersonMinutes.map { $0[m] }
                let combined = combineStatesAtMinute(states)
                combinedMinutes[m] = combined
                strictMinutes[m] = combined == .on ? .on : .off
                optimisticMinutes[m] = (combined == .on || combined == .possible) ? .on : .off
            }
        }

        let commonTimeline = compressMinuteStates(combinedMinutes)
        let guaranteedOn = compressMinuteStates(strictMinutes).filter { $0.state == .on }
        let includingPossibleOn = compressMinuteStates(optimisticMinutes).filter { $0.state == .on }
        let possibleOnlyExtensions = commonTimeline.filter { $0.state == .possible }

        var currentStatus: CurrentStatusSummary? = nil
        if dayKey == .today, let nowInfo {
            let nowMin = max(0, min(1439, nowInfo.nowMin))
            let perPersonNow: [PersonCurrentState] = peopleSchedules.enumerated().map { idx, schedule in
                let mins = perPersonMinutes[idx]
                let state = mins[nowMin]
                let nextChange = findNextChange(in: mins, nowMin: nowMin, currentState: state)
                return PersonCurrentState(
                    id: schedule.person.id,
                    name: schedule.person.name,
                    group: schedule.person.group,
                    state: state,
                    nextChangeMin: nextChange.nextMin,
                    nextChangeState: nextChange.nextState
                )
            }

            let combinedNow = combinedMinutes[nowMin]
            let allHavePowerNow = combinedNow == .on
            let allHavePowerOrPossibleNow = combinedNow == .on || combinedNow == .possible
            let activeWindow = guaranteedOn.first { nowMin >= $0.startMin && nowMin < $0.endMin }
            let activeWindowIncludingPossible = includingPossibleOn.first { nowMin >= $0.startMin && nowMin < $0.endMin }
            let nextCommonWindow = guaranteedOn.first { $0.startMin > nowMin }
            let nextCommonWindowIncludingPossible = includingPossibleOn.first { $0.startMin > nowMin }

            currentStatus = CurrentStatusSummary(
                nowMin: nowMin,
                nowFormatted: nowInfo.nowFormatted,
                allHavePowerNow: allHavePowerNow,
                allHavePowerOrPossibleNow: allHavePowerOrPossibleNow,
                perPersonNow: perPersonNow,
                activeWindow: activeWindow,
                activeWindowIncludingPossible: activeWindowIncludingPossible,
                nextCommonWindow: nextCommonWindow,
                nextCommonWindowIncludingPossible: nextCommonWindowIncludingPossible
            )
        }

        return DayComparison(
            dayKey: dayKey,
            dateStr: dateStr,
            dateLabel: ScheduleFormatter.formatDateLabelUk(dateStr),
            fullDateLabelUk: ScheduleFormatter.formatFullWeekdayDateUk(dateStr),
            people: peopleSchedules,
            selectedCount: selectedSchedules.count,
            hasInsufficientSelection: hasInsufficientSelection,
            hasAllSchedules: hasAllSchedules,
            waitingNames: waitingNames,
            emergencyNames: Array(Set(emergencyNames)),
            commonTimeline: commonTimeline,
            guaranteedOn: guaranteedOn,
            includingPossibleOn: includingPossibleOn,
            possibleOnlyExtensions: possibleOnlyExtensions,
            totalGuaranteedMinutes: guaranteedOn.reduce(0) { $0 + $1.durationMinutes },
            totalIncludingPossibleMinutes: includingPossibleOn.reduce(0) { $0 + $1.durationMinutes },
            currentStatus: currentStatus
        )
    }
}
