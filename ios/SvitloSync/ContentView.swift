import SwiftUI
import UIKit

struct ContentView: View {
    @State private var viewModel = ScheduleViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Segmented Day Picker + Possible Outage Toggle
                    Picker("День", selection: $viewModel.selectedDay) {
                        ForEach(DayKey.allCases) { key in
                            Text(key.titleUk).tag(key)
                        }
                    }
                    .pickerStyle(.segmented)

                    if let error = viewModel.errorMessage {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                        .padding(12)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }

                    if let day = viewModel.activeDay {
                        if day.dayKey == .today, let current = day.currentStatus {
                            liveStatusCard(current: current, day: day)
                        }

                        Toggle(isOn: $viewModel.includePossible) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Враховувати можливі відключення")
                                    .font(.subheadline.weight(.medium))
                                Text("Рахувати жовті зони як наявне світло")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))

                        TimelineChartView(day: day, includePossible: viewModel.includePossible)

                        commonWindowsSection(day: day)

                        addressesSection(day: day)

                        notificationsCard
                    } else if viewModel.isLoading {
                        ProgressView("Завантаження графіків...")
                            .padding(.top, 48)
                    } else {
                        ContentUnavailableView(
                            "Немає даних",
                            systemImage: "bolt.slash",
                            description: Text("Потягніть вниз, щоб оновити графіки.")
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("SvitloSync")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        if viewModel.isLoading {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            .refreshable {
                await viewModel.refresh()
            }
        }
        .task {
            await viewModel.refresh()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await viewModel.refresh() }
            }
        }
    }

    @ViewBuilder
    private func liveStatusCard(current: CurrentStatusSummary, day: DayComparison) -> some View {
        let statusColor: Color = current.allHavePowerNow
            ? .green
            : (current.allHavePowerOrPossibleNow ? .orange : .red)

        let title: String = current.allHavePowerNow
            ? "Світло є на обох адресах"
            : (current.allHavePowerOrPossibleNow ? "Можливе відключення" : "Не на обох адресах")

        let icon: String = current.allHavePowerNow
            ? "bolt.fill"
            : (current.allHavePowerOrPossibleNow ? "bolt.badge.clock.fill" : "bolt.slash.fill")

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(statusColor)
                Spacer()
                Text(current.nowFormatted)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Text("Практична, 1 + Речинського, 25")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            HStack {
                if let active = current.activeWindow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Поточне вікно")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(active.formattedInterval) · ще \(ScheduleFormatter.formatDurationUk(active.endMin - current.nowMin))")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                } else if let next = current.nextCommonWindow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Наступне спільне світло")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(next.formattedInterval) · через \(ScheduleFormatter.formatDurationUk(next.startMin - current.nowMin))")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                } else {
                    Text(day.hasAllSchedules ? "Сьогодні спільних вікон більше немає" : "Очікується графік")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("За добу")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(ScheduleFormatter.formatDurationUk(viewModel.totalCommonMinutes))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func commonWindowsSection(day: DayComparison) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Спільне світло (Київ)")
                    .font(.headline)
                Spacer()
                Text(ScheduleFormatter.formatDurationUk(viewModel.totalCommonMinutes))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.green)
            }

            if !day.hasAllSchedules {
                Text("Очікується графік для: \(day.waitingNames.joined(separator: ", "))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if viewModel.activeWindows.isEmpty {
                Text("На цю добу немає інтервалів, коли світло є одночасно на Практична, 1 та Речинського, 25.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.activeWindows) { window in
                        let isNow = day.dayKey == .today
                            && (day.currentStatus?.nowMin ?? -1) >= window.startMin
                            && (day.currentStatus?.nowMin ?? -1) < window.endMin

                        HStack {
                            Text(window.formattedInterval)
                                .font(.body.weight(.semibold).monospacedDigit())
                            Spacer()
                            if isNow {
                                Text("Зараз триває")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                            Text(window.formattedDuration)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            isNow ? Color.green.opacity(0.14) : Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func addressesSection(day: DayComparison) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Всі адреси")
                .font(.headline)

            ForEach(day.people) { schedule in
                let nowState = day.currentStatus?.perPersonNow.first { $0.id == schedule.person.id }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(schedule.person.name)
                                .font(.subheadline.weight(.semibold))
                            Text("\(schedule.person.regionLabel) · Група \(schedule.person.group)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let nowState {
                            Text(nowState.state.labelUk)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(colorForState(nowState.state))
                        }
                    }

                    if schedule.status == .scheduleApplies {
                        let offs = schedule.offRanges.isEmpty
                            ? "планових відключень немає"
                            : schedule.offRanges.map { $0.formattedInterval }.joined(separator: ", ")
                        Text("Відключення: \(offs)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Графік очікується")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var notificationsCard: some View {
        Toggle(
            isOn: Binding(
                get: { viewModel.notificationsEnabled },
                set: { newValue in
                    Task { await viewModel.toggleNotifications(newValue) }
                }
            )
        ) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Сповіщення на iPhone")
                    .font(.subheadline.weight(.medium))
                Text("Нагадувати за 10 хв до появи та за 15 хв до вимкнення спільного світла")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private func colorForState(_ state: SlotState) -> Color {
        switch state {
        case .on: return .green
        case .possible: return .orange
        case .off: return .red
        case .unknown: return .secondary
        }
    }
}
