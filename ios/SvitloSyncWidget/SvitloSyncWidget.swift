import SwiftUI
import UIKit
import WidgetKit

struct SvitloEntry: TimelineEntry {
    let date: Date
    let payload: SchedulesPayload?
}

struct SvitloTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> SvitloEntry {
        SvitloEntry(date: Date(), payload: ScheduleService.shared.loadCachedPayload())
    }

    func getSnapshot(in context: Context, completion: @escaping (SvitloEntry) -> Void) {
        if let cached = ScheduleService.shared.loadCachedPayload() {
            completion(SvitloEntry(date: Date(), payload: cached))
            return
        }
        Task {
            let fetched = try? await ScheduleService.shared.fetchSchedules()
            completion(SvitloEntry(date: Date(), payload: fetched))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SvitloEntry>) -> Void) {
        Task {
            let payload = (try? await ScheduleService.shared.fetchSchedules())
                ?? ScheduleService.shared.loadCachedPayload()
            let now = Date()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: now)
                ?? now.addingTimeInterval(900)
            let entry = SvitloEntry(date: now, payload: payload)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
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

    @ViewBuilder
    private var smallView: some View {
        if let day = entry.payload?.today, let cs = day.currentStatus {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: cs.allHavePowerNow ? "bolt.fill" : "bolt.slash.fill")
                        .foregroundStyle(cs.allHavePowerNow ? .green : .red)
                    Text("Київ (2 адр.)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                Text(cs.allHavePowerNow ? "Світло є" : "Не на обох")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(cs.allHavePowerNow ? .green : .red)

                Spacer()

                if let active = cs.activeWindow {
                    Text("До \(ScheduleFormatter.formatMinutes(active.endMin))")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    Text("Залиш. \(ScheduleFormatter.formatDurationUk(active.endMin - cs.nowMin))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if let next = cs.nextCommonWindow {
                    Text("Далі: \(next.formattedInterval)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                    Text("Через \(ScheduleFormatter.formatDurationUk(next.startMin - cs.nowMin))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Вікон більше немає")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .containerBackground(.fill.tertiary, for: .widget)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(.green)
                Text("SvitloSync")
                    .font(.headline)
                Text("Відкрийте додаток для оновлення")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .containerBackground(.fill.tertiary, for: .widget)
        }
    }

    @ViewBuilder
    private var mediumView: some View {
        if let day = entry.payload?.today, let cs = day.currentStatus {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(
                        cs.allHavePowerNow ? "Є на обох адресах" : "Не на обох адресах",
                        systemImage: cs.allHavePowerNow ? "bolt.fill" : "bolt.slash.fill"
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(cs.allHavePowerNow ? .green : .red)

                    Spacer()

                    Text("Разом: \(ScheduleFormatter.formatDurationUk(day.totalGuaranteedMinutes))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                // Mini 24-hour combined bar with hourly ticks
                GeometryReader { geo in
                    let width = geo.size.width
                    ZStack(alignment: .leading) {
                        Color.clear
                            .frame(width: width, height: 18)

                        ForEach(day.commonTimeline) { seg in
                            let x = (CGFloat(seg.startMin) / 1440.0) * width
                            let w = max(1, (CGFloat(seg.durationMinutes) / 1440.0) * width)
                            Rectangle()
                                .fill(seg.state == .on ? Color.green : (seg.state == .possible ? Color.orange : Color(.systemGray4)))
                                .frame(width: w, height: 18)
                                .offset(x: x)
                        }

                        ForEach(1..<24, id: \.self) { hour in
                            let x = (CGFloat(hour) / 24.0) * width
                            Rectangle()
                                .fill(Color.black.opacity(hour % 3 == 0 ? 0.45 : 0.2))
                                .frame(width: hour % 3 == 0 ? 1.2 : 0.6, height: 18)
                                .offset(x: x)
                        }

                        let nowX = (CGFloat(cs.nowMin) / 1440.0) * width
                        Rectangle()
                            .fill(Color.primary)
                            .frame(width: 2, height: 18)
                            .offset(x: nowX)
                    }
                    .frame(width: width, height: 18, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .frame(height: 18)

                // Upcoming common windows
                let upcoming = day.guaranteedOn.filter { $0.endMin > cs.nowMin }.prefix(3)
                if upcoming.isEmpty {
                    Text("На сьогодні спільних вікон більше немає")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        ForEach(Array(upcoming)) { win in
                            Text(win.formattedInterval)
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.16), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
            .containerBackground(.fill.tertiary, for: .widget)
        } else {
            smallView
        }
    }

    @ViewBuilder
    private var lockScreenView: some View {
        if let day = entry.payload?.today, let cs = day.currentStatus {
            VStack(alignment: .leading, spacing: 2) {
                Text(cs.allHavePowerNow ? "⚡ Світло на обох" : "⏳ Не на обох")
                    .font(.headline)
                if let active = cs.activeWindow {
                    Text("До \(ScheduleFormatter.formatMinutes(active.endMin))")
                        .font(.caption.monospacedDigit())
                } else if let next = cs.nextCommonWindow {
                    Text("Далі \(next.formattedInterval)")
                        .font(.caption.monospacedDigit())
                } else {
                    Text("Вікон більше немає")
                        .font(.caption)
                }
            }
            .containerBackground(.clear, for: .widget)
        } else {
            Text("SvitloSync")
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
        .description("Показує спільне світло (Практична, 1 + Речинського, 25) на головному екрані та екрані блокування.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
