import SwiftUI
import UIKit

struct TimelineChartView: View {
    let day: DayComparison
    let includePossible: Bool

    @State private var selectedTooltip: (title: String, range: TimeRange)?

    private var commonSegments: [TimeRange] {
        if includePossible {
            return day.commonTimeline
        }
        return day.commonTimeline.map { seg in
            seg.state == .possible ? TimeRange(startMin: seg.startMin, endMin: seg.endMin, state: .off) : seg
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("24-годинна шкала")
                        .font(.headline)
                    Text(day.dateLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let selectedTooltip {
                    Text("\(selectedTooltip.title): \(selectedTooltip.range.formattedInterval)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                }
            }

            // Hour labels 00..24 (every 3 hours crisp labels)
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Color.clear
                        .frame(width: width, height: 16)
                    ForEach([0, 3, 6, 9, 12, 15, 18, 21, 24], id: \.self) { hour in
                        let x = (CGFloat(hour) / 24.0) * width
                        Text(String(format: "%02d", hour))
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .position(
                                x: hour == 0 ? 8 : (hour == 24 ? width - 8 : x),
                                y: 8
                            )
                    }
                }
                .frame(width: width, height: 16, alignment: .leading)
            }
            .frame(height: 16)

            // Individual address rows
            ForEach(day.people) { schedule in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(schedule.person.name)
                            .font(.subheadline.weight(.semibold))
                        Text("· \(schedule.person.group)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer()
                        if schedule.status == .scheduleApplies {
                            Text(ScheduleFormatter.formatDurationUk(schedule.totalOnMinutes))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }

                    TimelineBarView(
                        segments: schedule.segments,
                        nowMin: day.currentStatus?.nowMin,
                        isCombined: false,
                        onTapSegment: { seg in
                            selectedTooltip = (schedule.person.name, seg)
                        }
                    )
                    .frame(height: 28)
                }
            }

            Divider()
                .padding(.vertical, 2)

            // Combined Kyiv intersection row
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Спільне світло (Київ)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.green)
                    Spacer()
                    Text(
                        ScheduleFormatter.formatDurationUk(
                            includePossible ? day.totalIncludingPossibleMinutes : day.totalGuaranteedMinutes
                        )
                    )
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.green)
                }

                TimelineBarView(
                    segments: commonSegments,
                    nowMin: day.currentStatus?.nowMin,
                    isCombined: true,
                    onTapSegment: { seg in
                        selectedTooltip = ("Спільне світло", seg)
                    }
                )
                .frame(height: 36)
            }

            // Legend
            HStack(spacing: 14) {
                legendItem(color: .green, title: "Світло є")
                legendItem(color: .orange, title: "Можливе")
                legendItem(color: .red, title: "Відключення")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 10, height: 10)
            Text(title)
        }
    }
}

private struct TimelineBarView: View {
    let segments: [TimeRange]
    let nowMin: Int?
    let isCombined: Bool
    let onTapSegment: (TimeRange) -> Void

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height

            ZStack(alignment: .leading) {
                Color.clear
                    .frame(width: width, height: height)

                // Colored schedule segments
                ForEach(segments) { seg in
                    let x = (CGFloat(seg.startMin) / 1440.0) * width
                    let w = max(1, (CGFloat(seg.durationMinutes) / 1440.0) * width)
                    Rectangle()
                        .fill(color(for: seg.state))
                        .frame(width: w, height: height)
                        .offset(x: x)
                        .onTapGesture {
                            onTapSegment(seg)
                        }
                }

                // 1-hour vertical dividers (every hour, emphasized every 3 hours)
                ForEach(1..<24, id: \.self) { hour in
                    let x = (CGFloat(hour) / 24.0) * width
                    let isMajor = hour % 3 == 0
                    Rectangle()
                        .fill(Color.black.opacity(isMajor ? 0.45 : 0.2))
                        .frame(width: isMajor ? 1.5 : 0.8, height: height)
                        .offset(x: x)
                        .allowsHitTesting(false)
                }

                // Current Kyiv time marker
                if let nowMin {
                    let x = (CGFloat(nowMin) / 1440.0) * width
                    Rectangle()
                        .fill(Color.primary)
                        .frame(width: 2, height: height)
                        .offset(x: x)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: width, height: height, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.primary.opacity(isCombined ? 0.22 : 0.1), lineWidth: 1)
            )
        }
    }

    private func color(for state: SlotState) -> Color {
        switch state {
        case .on:
            return isCombined ? Color.green : Color.green.opacity(0.88)
        case .possible:
            return Color.orange
        case .off:
            return isCombined ? Color(.systemGray4) : Color.red.opacity(0.85)
        case .unknown:
            return Color(.systemGray5)
        }
    }
}
