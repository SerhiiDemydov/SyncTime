import SwiftUI
import WidgetKit

struct SvitloEntry: TimelineEntry {
    let date: Date
    let payload: SchedulesPayload?
    let includePossible: Bool
}

struct SvitloTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SvitloEntry {
        SvitloEntry(
            date: Date(),
            payload: ScheduleService.shared.loadCachedPayload(),
            includePossible: AddressStore.loadIncludePossible()
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SvitloEntry) -> Void) {
        let includePossible = AddressStore.loadIncludePossible()
        if let cached = ScheduleService.shared.loadCachedPayload() {
            completion(SvitloEntry(date: Date(), payload: cached, includePossible: includePossible))
            return
        }
        Task {
            let fetched = try? await ScheduleService.shared.fetchSchedules()
            completion(SvitloEntry(date: Date(), payload: fetched, includePossible: includePossible))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SvitloEntry>) -> Void) {
        Task {
            let includePossible = AddressStore.loadIncludePossible()
            let addresses = AddressStore.loadAddresses()
            let payload = (try? await ScheduleService.shared.fetchSchedules(for: addresses))
                ?? ScheduleService.shared.loadCachedPayload()

            let now = Date()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: now)
                ?? now.addingTimeInterval(900)

            var entries: [SvitloEntry] = [
                SvitloEntry(date: now, payload: payload, includePossible: includePossible)
            ]

            // Add transition entries on exact window boundaries so widget flips immediately
            if let today = payload?.today {
                let windows = today.targetWindows(includePossible: includePossible)
                let boundaryMinutes = Set(windows.flatMap { [$0.startMin, $0.endMin] }).sorted()
                for m in boundaryMinutes where m > 0 && m < 1440 {
                    if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: today.dateStr, minutes: m),
                       targetDate > now && targetDate < nextRefresh {
                        let kyivAtTarget = ScheduleFormatter.kyivDateParts(from: targetDate)
                        let updatedToday = ScheduleEngine.compareDaySchedules(
                            dayKey: .today,
                            dateStr: today.dateStr,
                            peopleSchedules: today.people,
                            nowInfo: (kyivAtTarget.nowMin, kyivAtTarget.nowFormatted)
                        )
                        if let base = payload {
                            let stepPayload = SchedulesPayload(
                                fetchedAt: base.fetchedAt,
                                kyivTodayStr: base.kyivTodayStr,
                                kyivTomorrowStr: base.kyivTomorrowStr,
                                today: updatedToday,
                                tomorrow: base.tomorrow
                            )
                            entries.append(SvitloEntry(date: targetDate, payload: stepPayload, includePossible: includePossible))
                        }
                    }
                }
            }

            completion(Timeline(entries: entries, policy: .after(nextRefresh)))
        }
    }
}

private enum WidgetColors {
    static let yellowBg = Color(red: 0xF9 / 255.0, green: 0xE9 / 255.0, blue: 0x4F / 255.0)
    static let yellowAccent = Color(red: 0xF6 / 255.0, green: 0xE1 / 255.0, blue: 0x2F / 255.0)
    static let grayBg = Color(red: 0xD6 / 255.0, green: 0xD7 / 255.0, blue: 0xDB / 255.0)
    static let darkSurface = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)
    static let darkPill = Color(red: 0x28 / 255.0, green: 0x28 / 255.0, blue: 0x28 / 255.0)
}

struct SvitloSyncWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SvitloEntry

    var body: some View {
        switch family {
        case .accessoryRectangular:
            lockScreenView
        case .systemMedium:
            mediumView
        default:
            smallView
        }
    }

    private var today: DayComparison? {
        entry.payload?.today
    }

    private var hasValidSchedule: Bool {
        guard let day = today else { return false }
        return !day.people.isEmpty && !day.hasInsufficientSelection && day.emergencyNames.isEmpty && day.hasAllSchedules
    }

    private var isPowerOnNow: Bool {
        guard hasValidSchedule, let cs = today?.currentStatus else { return false }
        return cs.hasPowerNow(includePossible: entry.includePossible)
    }

    private var titleLabel: String {
        (today?.people.count ?? 0) == 1 ? "Світло" : "Спільне світло"
    }

    @ViewBuilder
    private var smallView: some View {
        if hasValidSchedule, let day = today, let cs = day.currentStatus {
            let active = cs.currentWindow(includePossible: entry.includePossible)
            let next = cs.nextWindow(includePossible: entry.includePossible)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(titleLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WidgetColors.darkSurface)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WidgetColors.darkSurface.opacity(isPowerOnNow ? 1 : 0.4))
                }

                Spacer(minLength: 2)

                if isPowerOnNow, let active {
                    Text("до \(ScheduleFormatter.formatMinutes(active.endMin))")
                        .font(.system(size: 26, weight: .bold).monospacedDigit())
                        .foregroundStyle(WidgetColors.darkSurface)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: active.endMin) {
                        HStack(spacing: 3) {
                            Text("ще")
                            Text(targetDate, style: .relative)
                        }
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(WidgetColors.darkSurface.opacity(0.7))
                        .lineLimit(1)
                    }

                    Text(next.map { "Далі о \(ScheduleFormatter.formatMinutes($0.startMin))" } ?? "На сьогодні все")
                        .font(.system(size: 11, weight: .regular).monospacedDigit())
                        .foregroundStyle(WidgetColors.darkSurface.opacity(0.6))
                        .lineLimit(1)
                } else if let next {
                    Text("о \(ScheduleFormatter.formatMinutes(next.startMin))")
                        .font(.system(size: 26, weight: .bold).monospacedDigit())
                        .foregroundStyle(WidgetColors.darkSurface)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: next.startMin) {
                        HStack(spacing: 3) {
                            Text("через")
                            Text(targetDate, style: .relative)
                        }
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(WidgetColors.darkSurface.opacity(0.7))
                        .lineLimit(1)
                    }

                    Text("Зараз немає")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(WidgetColors.darkSurface.opacity(0.6))
                        .lineLimit(1)
                } else {
                    Text("На сьогодні\nвсе")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(WidgetColors.darkSurface)
                    Spacer(minLength: 2)
                    Text("Вікон більше немає")
                        .font(.system(size: 11))
                        .foregroundStyle(WidgetColors.darkSurface.opacity(0.6))
                }
            }
            .containerBackground(isPowerOnNow ? WidgetColors.yellowBg : WidgetColors.grayBg, for: .widget)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(titleLabel)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WidgetColors.darkSurface)
                    Spacer()
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(WidgetColors.darkSurface.opacity(0.35))
                }
                Spacer()
                Text(today?.people.isEmpty == true ? "Додайте\nадреси" : "Даних\nнемає")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(WidgetColors.darkSurface)
                Spacer()
            }
            .containerBackground(WidgetColors.grayBg, for: .widget)
        }
    }

    @ViewBuilder
    private var mediumView: some View {
        if hasValidSchedule, let day = today, let cs = day.currentStatus {
            let active = cs.currentWindow(includePossible: entry.includePossible)
            let next = cs.nextWindow(includePossible: entry.includePossible)
            let totalMins = day.totalTargetMinutes(includePossible: entry.includePossible)
            let mask = day.commonHalfHourMask(includePossible: entry.includePossible)
            let upcoming = day.targetWindows(includePossible: entry.includePossible).filter { $0.endMin > cs.nowMin }.prefix(3)

            VStack(alignment: .leading, spacing: 8) {
                // Header
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        if isPowerOnNow, let active {
                            Text("\(titleLabel) до \(ScheduleFormatter.formatMinutes(active.endMin))")
                                .font(.system(size: 16, weight: .bold).monospacedDigit())
                                .foregroundStyle(WidgetColors.yellowAccent)
                            if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: active.endMin) {
                                HStack(spacing: 3) {
                                    Text("зараз є, ще")
                                    Text(targetDate, style: .relative)
                                }
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.65))
                            }
                        } else if let next {
                            Text("\(titleLabel) о \(ScheduleFormatter.formatMinutes(next.startMin))")
                                .font(.system(size: 16, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                            if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: next.startMin) {
                                HStack(spacing: 3) {
                                    Text("зараз немає, через")
                                    Text(targetDate, style: .relative)
                                }
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.65))
                            }
                        } else {
                            Text("На сьогодні все")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                            Text("Вікон більше немає")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 1) {
                        Text(ScheduleFormatter.formatDurationUk(totalMins))
                            .font(.system(size: 15, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                        Text("за добу")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.55))
                    }
                }

                // 48-tick horizontal mini bar
                VStack(spacing: 3) {
                    GeometryReader { geo in
                        let width = max(1, geo.size.width)
                        let step = width / 48.0

                        ZStack(alignment: .leading) {
                            Color.clear.frame(width: width, height: 18)

                            HStack(spacing: 0) {
                                ForEach(0..<48, id: \.self) { idx in
                                    let isOn = idx < mask.count ? mask[idx] : false
                                    Capsule()
                                        .fill(isOn ? WidgetColors.yellowAccent : Color.white.opacity(0.28))
                                        .frame(width: max(1.8, step * 0.48), height: isOn ? 18 : 11)
                                        .frame(width: step, height: 18)
                                }
                            }

                            let nowX = min(width - 2, max(0, (CGFloat(cs.nowMin) / 1440.0) * width - 1))
                            Capsule()
                                .fill(Color.white)
                                .frame(width: 2.5, height: 22)
                                .offset(x: nowX)
                        }
                        .frame(width: width, height: 22, alignment: .leading)
                    }
                    .frame(height: 22)

                    HStack {
                        ForEach([0, 6, 12, 18, 24], id: \.self) { h in
                            Text(String(format: "%02d", h))
                                .font(.system(size: 9, weight: .medium).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.45))
                            if h < 24 { Spacer() }
                        }
                    }
                }

                // Bottom window pills
                if !upcoming.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(upcoming)) { win in
                            let isWinActive = cs.nowMin >= win.startMin && cs.nowMin < win.endMin
                            Text(win.formattedInterval)
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(isWinActive ? WidgetColors.darkSurface : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    isWinActive ? WidgetColors.yellowAccent : WidgetColors.darkPill,
                                    in: Capsule()
                                )
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .containerBackground(WidgetColors.darkSurface, for: .widget)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(titleLabel)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(today?.people.isEmpty == true ? "Додайте адреси в додатку" : "Даних немає")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.7))
                Spacer()
            }
            .containerBackground(WidgetColors.darkSurface, for: .widget)
        }
    }

    @ViewBuilder
    private var lockScreenView: some View {
        if hasValidSchedule, let day = today, let cs = day.currentStatus {
            let active = cs.currentWindow(includePossible: entry.includePossible)
            let next = cs.nextWindow(includePossible: entry.includePossible)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                    Text(titleLabel)
                }
                .font(.caption.weight(.semibold))

                if isPowerOnNow, let active {
                    Text("до \(ScheduleFormatter.formatMinutes(active.endMin))")
                        .font(.headline.weight(.bold).monospacedDigit())
                    if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: active.endMin) {
                        HStack(spacing: 3) {
                            Text("ще")
                            Text(targetDate, style: .relative)
                        }
                        .font(.caption2.monospacedDigit())
                    }
                } else if let next {
                    Text("о \(ScheduleFormatter.formatMinutes(next.startMin))")
                        .font(.headline.weight(.bold).monospacedDigit())
                    if let targetDate = ScheduleFormatter.kyivTargetDate(dateStr: day.dateStr, minutes: next.startMin) {
                        HStack(spacing: 3) {
                            Text("через")
                            Text(targetDate, style: .relative)
                        }
                        .font(.caption2.monospacedDigit())
                    }
                } else {
                    Text("На сьогодні все")
                        .font(.caption.weight(.semibold))
                }
            }
            .containerBackground(.clear, for: .widget)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("SvitloSync")
                    .font(.headline)
                Text("Даних немає")
                    .font(.caption)
            }
            .containerBackground(.clear, for: .widget)
        }
    }
}

@main
struct SvitloSyncWidget: Widget {
    let kind: String = "SvitloSyncWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SvitloTimelineProvider()) { entry in
            SvitloSyncWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Спільне світло")
        .description("Показує спільне світло для вибраних адрес на головному екрані та екрані блокування.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
