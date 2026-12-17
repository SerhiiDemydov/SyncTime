import Foundation

private struct YasnoSlotDTO: Decodable {
    let start: Int
    let end: Int
    let type: String
}

private struct YasnoDayDTO: Decodable {
    let slots: [YasnoSlotDTO]?
    let date: String?
    let status: String?
}

private struct YasnoGroupDTO: Decodable {
    let today: YasnoDayDTO?
    let tomorrow: YasnoDayDTO?
    let updatedOn: String?
}

private struct HourlyOutageResponseDTO: Decodable {
    struct FactDTO: Decodable {
        let data: [String: [String: [String: String]]]?
        let update: String?
    }

    let lastUpdated: String?
    let fact: FactDTO?
}

private enum SourceFeedData {
    case yasno([String: YasnoGroupDTO])
    case hourly(HourlyOutageResponseDTO)
    case empty
}

public actor ScheduleService {
    public static let shared = ScheduleService()

    private static let cacheKey = "svitlosync.cachedPayload.v2"
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    public func fetchSchedules(for addresses: [PersonConfig]? = nil) async throws -> SchedulesPayload {
        let targetAddresses = addresses ?? AddressStore.loadAddresses()
        let now = Date()
        let kyivNow = ScheduleFormatter.kyivDateParts(from: now)
        let todayStr = kyivNow.dateStr
        let tomorrowStr = ScheduleFormatter.addDays(to: todayStr, days: 1)

        if targetAddresses.isEmpty {
            let today = ScheduleEngine.compareDaySchedules(
                dayKey: .today,
                dateStr: todayStr,
                peopleSchedules: [],
                nowInfo: (kyivNow.nowMin, kyivNow.nowFormatted)
            )
            let tomorrow = ScheduleEngine.compareDaySchedules(
                dayKey: .tomorrow,
                dateStr: tomorrowStr,
                peopleSchedules: []
            )
            let payload = SchedulesPayload(
                fetchedAt: now,
                kyivTodayStr: todayStr,
                kyivTomorrowStr: tomorrowStr,
                today: today,
                tomorrow: tomorrow
            )
            saveCachedPayload(payload)
            return payload
        }

        let uniqueSources = Array(Set(targetAddresses.map { $0.source }))
        var feeds: [OutageSource: SourceFeedData] = [:]
        var firstError: Error?

        await withTaskGroup(of: (OutageSource, Result<SourceFeedData, Error>).self) { group in
            for source in uniqueSources {
                group.addTask {
                    do {
                        let data = try await self.fetchFeed(for: source)
                        return (source, .success(data))
                    } catch {
                        return (source, .failure(error))
                    }
                }
            }

            for await (source, result) in group {
                switch result {
                case .success(let feedData):
                    feeds[source] = feedData
                case .failure(let error):
                    if firstError == nil { firstError = error }
                }
            }
        }

        let requiredLiveSources = uniqueSources.filter { $0 != .unsupported }
        if !requiredLiveSources.isEmpty && feeds.filter({ $0.key != .unsupported }).isEmpty, let firstError {
            throw firstError
        }

        let todayPeople = targetAddresses.map { person in
            parsePerson(
                person: person,
                feed: feeds[person.source] ?? .empty,
                dayKey: .today,
                dateStr: todayStr
            )
        }

        let tomorrowPeople = targetAddresses.map { person in
            parsePerson(
                person: person,
                feed: feeds[person.source] ?? .empty,
                dayKey: .tomorrow,
                dateStr: tomorrowStr
            )
        }

        let today = ScheduleEngine.compareDaySchedules(
            dayKey: .today,
            dateStr: todayStr,
            peopleSchedules: todayPeople,
            nowInfo: (kyivNow.nowMin, kyivNow.nowFormatted)
        )
        let tomorrow = ScheduleEngine.compareDaySchedules(
            dayKey: .tomorrow,
            dateStr: tomorrowStr,
            peopleSchedules: tomorrowPeople
        )

        let payload = SchedulesPayload(
            fetchedAt: now,
            kyivTodayStr: todayStr,
            kyivTomorrowStr: tomorrowStr,
            today: today,
            tomorrow: tomorrow
        )

        saveCachedPayload(payload)
        return payload
    }

    public nonisolated func recomputePayload(
        _ payload: SchedulesPayload,
        with addresses: [PersonConfig]
    ) -> SchedulesPayload {
        let now = Date()
        let kyivNow = ScheduleFormatter.kyivDateParts(from: now)

        let updatedTodayPeople: [PersonDaySchedule] = addresses.map { addr in
            if let existing = payload.today.people.first(where: { $0.person.id == addr.id }) {
                return PersonDaySchedule(
                    person: addr,
                    dateStr: existing.dateStr,
                    status: existing.status,
                    updatedOn: existing.updatedOn,
                    segments: existing.segments,
                    onRanges: existing.onRanges,
                    offRanges: existing.offRanges,
                    possibleRanges: existing.possibleRanges,
                    totalOnMinutes: existing.totalOnMinutes,
                    totalPossibleMinutes: existing.totalPossibleMinutes,
                    totalOffMinutes: existing.totalOffMinutes
                )
            }
            return ScheduleEngine.buildPersonSchedule(
                person: addr,
                dateStr: payload.kyivTodayStr,
                status: .missing,
                updatedOn: nil,
                minutes: Array(repeating: .unknown, count: 1440)
            )
        }

        let updatedTomorrowPeople: [PersonDaySchedule] = addresses.map { addr in
            if let existing = payload.tomorrow.people.first(where: { $0.person.id == addr.id }) {
                return PersonDaySchedule(
                    person: addr,
                    dateStr: existing.dateStr,
                    status: existing.status,
                    updatedOn: existing.updatedOn,
                    segments: existing.segments,
                    onRanges: existing.onRanges,
                    offRanges: existing.offRanges,
                    possibleRanges: existing.possibleRanges,
                    totalOnMinutes: existing.totalOnMinutes,
                    totalPossibleMinutes: existing.totalPossibleMinutes,
                    totalOffMinutes: existing.totalOffMinutes
                )
            }
            return ScheduleEngine.buildPersonSchedule(
                person: addr,
                dateStr: payload.kyivTomorrowStr,
                status: .missing,
                updatedOn: nil,
                minutes: Array(repeating: .unknown, count: 1440)
            )
        }

        let today = ScheduleEngine.compareDaySchedules(
            dayKey: .today,
            dateStr: payload.kyivTodayStr,
            peopleSchedules: updatedTodayPeople,
            nowInfo: kyivNow.dateStr == payload.kyivTodayStr ? (kyivNow.nowMin, kyivNow.nowFormatted) : nil
        )
        let tomorrow = ScheduleEngine.compareDaySchedules(
            dayKey: .tomorrow,
            dateStr: payload.kyivTomorrowStr,
            peopleSchedules: updatedTomorrowPeople
        )

        let updated = SchedulesPayload(
            fetchedAt: payload.fetchedAt,
            kyivTodayStr: payload.kyivTodayStr,
            kyivTomorrowStr: payload.kyivTomorrowStr,
            today: today,
            tomorrow: tomorrow
        )
        saveCachedPayload(updated)
        return updated
    }

    public nonisolated func loadCachedPayload() -> SchedulesPayload? {
        let store = AddressStore.sharedDefaults()
        guard let data = store.data(forKey: Self.cacheKey) else { return nil }
        guard let decoded = try? JSONDecoder().decode(SchedulesPayload.self, from: data) else {
            return nil
        }

        let savedAddresses = AddressStore.loadAddresses()
        if savedAddresses.isEmpty {
            return nil
        }
        if decoded.today.people.map(\.person) != savedAddresses {
            return recomputePayload(decoded, with: savedAddresses)
        }

        let now = Date()
        let kyivNow = ScheduleFormatter.kyivDateParts(from: now)
        guard kyivNow.dateStr == decoded.kyivTodayStr else {
            return decoded
        }

        let refreshedToday = ScheduleEngine.compareDaySchedules(
            dayKey: .today,
            dateStr: decoded.kyivTodayStr,
            peopleSchedules: decoded.today.people,
            nowInfo: (kyivNow.nowMin, kyivNow.nowFormatted)
        )
        return SchedulesPayload(
            fetchedAt: decoded.fetchedAt,
            kyivTodayStr: decoded.kyivTodayStr,
            kyivTomorrowStr: decoded.kyivTomorrowStr,
            today: refreshedToday,
            tomorrow: decoded.tomorrow
        )
    }

    private nonisolated func saveCachedPayload(_ payload: SchedulesPayload) {
        guard let data = try? JSONEncoder().encode(payload) else { return }
        AddressStore.sharedDefaults().set(data, forKey: Self.cacheKey)
    }

    private func fetchFeed(for source: OutageSource) async throws -> SourceFeedData {
        guard let url = source.feedURL else {
            return .empty
        }
        if source.isHourlyFeed {
            let hourly: HourlyOutageResponseDTO = try await fetchJSON(url: url)
            return .hourly(hourly)
        } else {
            let yasno: [String: YasnoGroupDTO] = try await fetchJSON(url: url)
            return .yasno(yasno)
        }
    }

    private func fetchJSON<T: Decodable>(url: URL) async throws -> T {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("SvitloSync-iOS/2.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func parsePerson(
        person: PersonConfig,
        feed: SourceFeedData,
        dayKey: DayKey,
        dateStr: String
    ) -> PersonDaySchedule {
        switch feed {
        case .yasno(let yasnoMap):
            return parseYasno(person: person, yasno: yasnoMap, dayKey: dayKey, fallbackDateStr: dateStr)
        case .hourly(let response):
            return parseHourlyOutage(
                person: person,
                response: response,
                targetDateStr: dateStr,
                fillThirtyMinGaps: person.source == .poltava
            )
        case .empty:
            return ScheduleEngine.buildPersonSchedule(
                person: person,
                dateStr: dateStr,
                status: .missing,
                updatedOn: nil,
                minutes: Array(repeating: .unknown, count: 1440)
            )
        }
    }

    private func parseYasno(
        person: PersonConfig,
        yasno: [String: YasnoGroupDTO],
        dayKey: DayKey,
        fallbackDateStr: String
    ) -> PersonDaySchedule {
        let groupDTO = yasno[person.group]
        let dayDTO = dayKey == .today ? groupDTO?.today : groupDTO?.tomorrow
        let dateStr = dayDTO?.date.map { String($0.prefix(10)) } ?? fallbackDateStr
        let updatedOn = groupDTO?.updatedOn

        var status: ScheduleStatus = .missing
        switch dayDTO?.status {
        case "ScheduleApplies": status = .scheduleApplies
        case "WaitingForSchedule": status = .waitingForSchedule
        case "EmergencyShutdowns": status = .emergencyShutdowns
        default: status = .missing
        }

        var minutes = Array(repeating: SlotState.unknown, count: 1440)
        let slots = dayDTO?.slots ?? []

        if status == .scheduleApplies && !slots.isEmpty {
            for slot in slots {
                let start = max(0, min(1440, slot.start))
                let end = max(0, min(1440, slot.end))
                let mapped: SlotState
                switch slot.type {
                case "NotPlanned": mapped = .on
                case "Definite": mapped = .off
                case "Possible": mapped = .possible
                default: mapped = .unknown
                }
                guard start < end else { continue }
                for m in start..<end {
                    minutes[m] = mapped
                }
            }
        } else if status == .scheduleApplies && slots.isEmpty {
            status = .waitingForSchedule
        }

        return ScheduleEngine.buildPersonSchedule(
            person: person,
            dateStr: dateStr,
            status: status,
            updatedOn: updatedOn,
            minutes: minutes
        )
    }

    private func parseHourlyOutage(
        person: PersonConfig,
        response: HourlyOutageResponseDTO,
        targetDateStr: String,
        fillThirtyMinGaps: Bool
    ) -> PersonDaySchedule {
        let factData = response.fact?.data ?? [:]
        let updatedOn = response.lastUpdated ?? response.fact?.update
        let groupKey = "GPV\(person.group)"

        var matchedHours: [String: String]?
        for (tsKey, groups) in factData {
            guard let sec = TimeInterval(tsKey) else { continue }
            if ScheduleFormatter.epochSecToKyivDateStr(sec) == targetDateStr {
                matchedHours = groups[groupKey]
                break
            }
        }

        guard let hoursMap = matchedHours else {
            return ScheduleEngine.buildPersonSchedule(
                person: person,
                dateStr: targetDateStr,
                status: .waitingForSchedule,
                updatedOn: updatedOn,
                minutes: Array(repeating: .unknown, count: 1440)
            )
        }

        var halfHours = Array(repeating: SlotState.unknown, count: 48)
        for hour in 1...24 {
            let code = hoursMap[String(hour)]
            let firstIdx = (hour - 1) * 2
            let secondIdx = firstIdx + 1

            let pair: (SlotState, SlotState)
            switch code {
            case "yes": pair = (.on, .on)
            case "no": pair = (.off, .off)
            case "maybe": pair = (.possible, .possible)
            case "first": pair = (.off, .on)
            case "second": pair = (.on, .off)
            case "mfirst": pair = (.possible, .on)
            case "msecond": pair = (.on, .possible)
            default: pair = (.unknown, .unknown)
            }
            halfHours[firstIdx] = pair.0
            halfHours[secondIdx] = pair.1
        }

        if fillThirtyMinGaps {
            for i in 0..<48 where halfHours[i] == .on {
                let prev: SlotState? = i > 0 ? halfHours[i - 1] : nil
                let next: SlotState? = i < 47 ? halfHours[i + 1] : nil
                if (prev == .off && next == .possible) || (prev == .possible && next == .off) {
                    halfHours[i] = .off
                }
            }
        }

        var minutes = Array(repeating: SlotState.unknown, count: 1440)
        for i in 0..<48 {
            let startMin = i * 30
            let endMin = startMin + 30
            for m in startMin..<endMin {
                minutes[m] = halfHours[i]
            }
        }

        return ScheduleEngine.buildPersonSchedule(
            person: person,
            dateStr: targetDateStr,
            status: .scheduleApplies,
            updatedOn: updatedOn,
            minutes: minutes
        )
    }
}
