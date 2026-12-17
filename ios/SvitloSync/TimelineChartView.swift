import SwiftUI

struct AddressesTimelineCard: View {
    let day: DayComparison
    let addressesCount: Int
    let includePossible: Bool
    let onToggleInclude: (String) -> Void
    let onSelectAddress: (PersonDaySchedule) -> Void
    let onAddAddress: () -> Void

    @State private var selectedSegment: (range: TimeRange, label: String)?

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
            // Card header: Адреси + count
            HStack(alignment: .firstTextBaseline) {
                Text("Адреси")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(DesignTokens.cardDark)
                Spacer()
                Text("\(addressesCount) з \(ScheduleConstants.maxAddresses)")
                    .font(.system(size: 15, weight: .regular).monospacedDigit())
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
            }

            // Scrub / tap hint bar
            scrubBanner

            // Combined Kyiv/selected intersection timeline (when 2+ addresses exist)
            if day.people.count >= 2 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Спільне світло")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                        Spacer()
                        if day.hasInsufficientSelection {
                            Text("Позначте від 2")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(DesignTokens.mutedTextOnLight)
                        } else if !day.emergencyNames.isEmpty {
                            Text("Екстрені")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(DesignTokens.mutedTextOnLight)
                        } else {
                            Text(ScheduleFormatter.formatDurationUk(day.totalTargetMinutes(includePossible: includePossible)))
                                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                                .foregroundStyle(DesignTokens.cardDark)
                        }
                    }

                    hourRuler

                    ScrubTimelineBarView(
                        segments: day.hasInsufficientSelection ? [] : commonSegments,
                        nowMin: day.currentStatus?.nowMin,
                        barHeight: 18,
                        onScrubSegment: { seg in
                            selectedSegment = (seg, "\(seg.formattedInterval), \(seg.state.labelUk.lowercased())")
                        }
                    )

                    Text(
                        day.hasInsufficientSelection
                            ? "Позначте щонайменше 2 адреси, щоб порахувати спільне світло."
                            : "Спільне світло рахуємо для позначених адрес. Зараз їх \(day.selectedCount)."
                    )
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                }
                .padding(.bottom, 4)

                Divider()
                    .overlay(Color.black.opacity(0.08))
            } else if day.people.count == 1 {
                hourRuler
            }

            // Individual addresses
            ForEach(Array(day.people.enumerated()), id: \.element.id) { index, schedule in
                addressRow(schedule: schedule, showCheckmark: day.people.count >= 2)

                if index < day.people.count - 1 {
                    Divider()
                        .overlay(Color.black.opacity(0.06))
                }
            }

            // Add address button (max 8)
            addAddressButton

            // 2x2 Legend
            if !day.people.isEmpty {
                legendGrid
                    .padding(.top, 2)
            }
        }
        .padding(18)
        .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: DesignTokens.radiusCard, style: .continuous))
    }

    @ViewBuilder
    private var scrubBanner: some View {
        if let selectedSegment {
            HStack {
                Text(selectedSegment.label)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    self.selectedSegment = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .accessibilityLabel("Скинути вибір відрізка")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(DesignTokens.cardDark, in: Capsule())
        } else {
            HStack {
                Text("Торкніться шкали, і побачите час")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color.black.opacity(0.05), in: Capsule())
        }
    }

    private var hourRuler: some View {
        GeometryReader { geo in
            let width = geo.size.width
            VStack(spacing: 3) {
                // Vertical tick marks (25 marks for 0..24)
                ZStack(alignment: .leading) {
                    Color.clear.frame(width: width, height: 6)
                    ForEach(0...24, id: \.self) { hour in
                        let x = (CGFloat(hour) / 24.0) * width
                        let isMajor = hour % 3 == 0
                        Rectangle()
                            .fill(Color.black.opacity(isMajor ? 0.35 : 0.15))
                            .frame(width: 1, height: isMajor ? 6 : 3.5)
                            .position(x: hour == 24 ? width - 0.5 : (hour == 0 ? 0.5 : x), y: isMajor ? 3 : 4)
                    }
                }
                .frame(height: 6)

                // Labels 00 03 06 09 12 15 18 21 24
                ZStack(alignment: .leading) {
                    Color.clear.frame(width: width, height: 14)
                    ForEach([0, 3, 6, 9, 12, 15, 18, 21, 24], id: \.self) { hour in
                        let x = (CGFloat(hour) / 24.0) * width
                        Text(String(format: "%02d", hour))
                            .font(.system(size: 10, weight: .regular).monospacedDigit())
                            .foregroundStyle(DesignTokens.mutedTextOnLight)
                            .position(
                                x: hour == 0 ? 8 : (hour == 24 ? width - 8 : x),
                                y: 7
                            )
                    }
                }
                .frame(height: 14)
            }
        }
        .frame(height: 23)
    }

    @ViewBuilder
    private func addressRow(schedule: PersonDaySchedule, showCheckmark: Bool) -> some View {
        let nowMin = day.currentStatus?.nowMin
        let pill = statusBadgeInfo(for: schedule, nowMin: nowMin)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if showCheckmark {
                    Button {
                        onToggleInclude(schedule.person.id)
                    } label: {
                        ZStack {
                            if schedule.person.includeInCommon {
                                Circle()
                                    .fill(DesignTokens.cardDark)
                                    .frame(width: 24, height: 24)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Circle()
                                    .stroke(Color.black.opacity(0.24), lineWidth: 1.5)
                                    .frame(width: 24, height: 24)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        schedule.person.includeInCommon
                            ? "Вилучити \(schedule.person.name) зі спільного світла"
                            : "Додати \(schedule.person.name) до спільного світла"
                    )
                }

                Button {
                    onSelectAddress(schedule)
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(schedule.person.name)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DesignTokens.cardDark)
                                .lineLimit(1)

                            Text(addressSubtitle(for: schedule))
                                .font(.system(size: 12, weight: .regular).monospacedDigit())
                                .foregroundStyle(DesignTokens.mutedTextOnLight)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 6)

                        Text(pill.text)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(pill.fg)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(pill.bg, in: Capsule())

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.35))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            ScrubTimelineBarView(
                segments: schedule.status == .scheduleApplies ? schedule.segments : [],
                nowMin: nowMin,
                barHeight: 16,
                onScrubSegment: { seg in
                    selectedSegment = (seg, "\(schedule.person.name): \(seg.formattedInterval), \(seg.state.labelUk.lowercased())")
                }
            )
        }
    }

    private func addressSubtitle(for schedule: PersonDaySchedule) -> String {
        if schedule.status == .scheduleApplies {
            let mins = includePossible ? (schedule.totalOnMinutes + schedule.totalPossibleMinutes) : schedule.totalOnMinutes
            return "гр. \(schedule.person.group), \(ScheduleFormatter.formatDurationUk(mins))"
        } else if schedule.status == .emergencyShutdowns {
            return "гр. \(schedule.person.group), екстрені"
        } else {
            return "гр. \(schedule.person.group), даних немає"
        }
    }

    private func statusBadgeInfo(for schedule: PersonDaySchedule, nowMin: Int?) -> (text: String, bg: Color, fg: Color) {
        if schedule.status == .emergencyShutdowns {
            return ("екстрені", DesignTokens.cardDark, .white)
        }
        guard schedule.status == .scheduleApplies else {
            return ("даних немає", Color.black.opacity(0.06), DesignTokens.mutedTextOnLight)
        }

        if let nowMin {
            let mins = ScheduleEngine.expandSegmentsToMinutes(schedule.segments)
            let clamped = max(0, min(1439, nowMin))
            let cur = mins[clamped]
            let isOnNow = cur == .on || (includePossible && cur == .possible)

            var changeMin = 1440
            if clamped + 1 < 1440 {
                for m in (clamped + 1)..<1440 {
                    let mOn = mins[m] == .on || (includePossible && mins[m] == .possible)
                    if mOn != isOnNow {
                        changeMin = m
                        break
                    }
                }
            }

            let formattedTime = ScheduleFormatter.formatMinutes(changeMin)
            if isOnNow {
                return ("є до \(formattedTime)", DesignTokens.yellowScale, DesignTokens.cardDark)
            } else {
                return ("немає до \(formattedTime)", DesignTokens.cardDark, .white)
            }
        } else {
            let totalOn = includePossible ? (schedule.totalOnMinutes + schedule.totalPossibleMinutes) : schedule.totalOnMinutes
            return ("\(ScheduleFormatter.formatDurationUk(totalOn))", DesignTokens.yellowScale.opacity(0.45), DesignTokens.cardDark)
        }
    }

    @ViewBuilder
    private var addAddressButton: some View {
        let isAtLimit = addressesCount >= ScheduleConstants.maxAddresses
        VStack(spacing: 6) {
            Button(action: onAddAddress) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(isAtLimit ? Color.black.opacity(0.18) : DesignTokens.cardDark)
                            .frame(width: 24, height: 24)
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Text(addressesCount == 1 ? "Додати ще адресу" : "Додати адресу")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isAtLimit ? DesignTokens.mutedTextOnLight : DesignTokens.cardDark)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.black.opacity(isAtLimit ? 0.04 : 0.06), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isAtLimit)

            if isAtLimit {
                Text("Це максимум. Щоб додати нову адресу, видаліть одну з наявних.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var legendGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                legendSwatch(title: "Світло є") {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(DesignTokens.yellowScale)
                }
                legendSwatch(title: "Можливе відключення") {
                    DiagonalHatchPattern()
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.25), lineWidth: 0.8))
                }
            }
            HStack(spacing: 16) {
                legendSwatch(title: "Відключення") {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(DesignTokens.cardDark)
                }
                legendSwatch(title: "Даних немає") {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.25), lineWidth: 0.8))
                }
            }
        }
    }

    private func legendSwatch<Swatch: View>(title: String, @ViewBuilder swatch: () -> Swatch) -> some View {
        HStack(spacing: 8) {
            swatch()
                .frame(width: 22, height: 12)
            Text(title)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(DesignTokens.mutedTextOnLight)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScrubTimelineBarView: View {
    let segments: [TimeRange]
    let nowMin: Int?
    var barHeight: CGFloat = 16
    var showHourTicks: Bool = true
    var onScrubSegment: ((TimeRange) -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)

            ZStack(alignment: .leading) {
                // Base empty / no-data track
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white)
                    .frame(width: width, height: barHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.black.opacity(0.18), lineWidth: 1)
                    )

                // Colored segments clipped inside bar
                ZStack(alignment: .leading) {
                    Color.clear.frame(width: width, height: barHeight)

                    ForEach(segments) { seg in
                        let x = (CGFloat(seg.startMin) / 1440.0) * width
                        let w = max(1, (CGFloat(seg.durationMinutes) / 1440.0) * width)

                        segmentFill(for: seg.state)
                            .frame(width: w, height: barHeight)
                            .offset(x: x)
                            .accessibilityLabel("\(seg.formattedInterval), \(seg.state.labelUk.lowercased())")
                    }

                    if showHourTicks {
                        ForEach(1..<24, id: \.self) { hour in
                            let x = (CGFloat(hour) / 24.0) * width
                            let isMajor = hour % 3 == 0
                            Rectangle()
                                .fill(Color.black.opacity(isMajor ? 0.25 : 0.12))
                                .frame(width: isMajor ? 1 : 0.6, height: barHeight)
                                .offset(x: x)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .frame(width: width, height: barHeight, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                // Current Kyiv time marker protruding slightly like Slide 3
                if let nowMin {
                    let x = min(width - 4, max(0, (CGFloat(nowMin) / 1440.0) * width - 2))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 4, height: barHeight + 6)
                        .overlay(
                            Capsule()
                                .stroke(DesignTokens.cardDark, lineWidth: 1.5)
                        )
                        .offset(x: x)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: width, height: barHeight + 6, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let onScrubSegment, !segments.isEmpty else { return }
                        let ratio = min(0.9999, max(0, value.location.x / width))
                        let minute = Int(ratio * 1440.0)
                        if let matched = segments.first(where: { minute >= $0.startMin && minute < $0.endMin }) {
                            onScrubSegment(matched)
                        }
                    }
            )
        }
        .frame(height: barHeight + 6)
    }

    @ViewBuilder
    private func segmentFill(for state: SlotState) -> some View {
        switch state {
        case .on:
            Rectangle().fill(DesignTokens.yellowScale)
        case .possible:
            DiagonalHatchPattern()
        case .off:
            Rectangle().fill(DesignTokens.cardDark)
        case .unknown:
            Rectangle().fill(Color.white)
        }
    }
}
