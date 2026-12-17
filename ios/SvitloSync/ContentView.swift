import SwiftUI

struct ContentView: View {
    @State private var viewModel = ScheduleViewModel()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showAddAddressSheet = false
    @State private var showNotificationsSheet = false
    @State private var selectedAddressDetail: PersonDaySchedule? = nil

    var body: some View {
        ZStack {
            (viewModel.isPowerOnNowForBackground ? DesignTokens.bgPowerOn : DesignTokens.bgPowerOff)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.28), value: viewModel.isPowerOnNowForBackground)

            if viewModel.addresses.isEmpty {
                onboardingView
            } else {
                mainDashboardScrollView
            }
        }
        .sheet(isPresented: $showAddAddressSheet) {
            AddAddressWizardSheet { name, cityItem, group in
                viewModel.addAddress(name: name, cityItem: cityItem, group: group)
            }
        }
        .sheet(isPresented: $showNotificationsSheet) {
            NotificationSettingsSheet(viewModel: viewModel)
        }
        .sheet(item: $selectedAddressDetail) { schedule in
            AddressDetailSheet(
                schedule: schedule,
                dayKey: viewModel.selectedDay,
                nowMin: viewModel.activeDay?.currentStatus?.nowMin,
                includePossible: viewModel.includePossible,
                onUpdate: { updated in
                    viewModel.updateAddress(updated)
                },
                onDelete: { id in
                    viewModel.deleteAddress(id: id)
                }
            )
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

    // MARK: - First Launch / Onboarding (0 addresses)

    private var onboardingView: some View {
        VStack(spacing: 0) {
            Spacer()

            // Decorative tilted emblem card
            ZStack {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(Color.black.opacity(0.08))
                    .frame(width: 144, height: 162)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -14, y: 10)

                ZStack {
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .fill(DesignTokens.cardDark)
                        .frame(width: 144, height: 162)

                    // 24 decorative radial rays
                    ForEach(0..<24, id: \.self) { i in
                        let deg = Double(i) * 15.0
                        let rad = (deg - 90.0) * .pi / 180.0
                        Capsule()
                            .fill(Color.black.opacity(0.32))
                            .frame(width: 2.2, height: 12)
                            .rotationEffect(.degrees(deg))
                            .offset(
                                x: CGFloat(cos(rad)) * 102,
                                y: CGFloat(sin(rad)) * 102
                            )
                    }

                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(DesignTokens.bgPowerOn)
                        .frame(width: 66, height: 66)
                        .overlay(
                            SvitloBoltIcon(wingColor: DesignTokens.cardDark, coreColor: .white)
                                .frame(width: 44, height: 44)
                        )
                }
                .rotationEffect(.degrees(7))
            }
            .frame(height: 230)

            Spacer().frame(height: 28)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Коли світло є")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(DesignTokens.cardDark)

                    HStack(spacing: 8) {
                        Text("одночасно")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(DesignTokens.bgPowerOn)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 4)
                            .background(DesignTokens.cardDark, in: Capsule())
                    }

                    Text("в різних місцях")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(DesignTokens.cardDark)
                }

                Text("Додайте свої адреси, і ми знайдемо спільні години за графіками відключень.")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

            Spacer()

            Button {
                showAddAddressSheet = true
            } label: {
                Text("Додати першу адресу")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: DesignTokens.primaryButtonHeight)
                    .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
        }
    }

    // MARK: - Main Dashboard (1..8 addresses)

    private var mainDashboardScrollView: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerRow

                daySegmentedPicker

                if let err = viewModel.errorMessage {
                    errorBanner(message: err)
                }

                heroDarkCard

                if viewModel.addresses.count >= 2, let day = viewModel.activeDay {
                    commonWindowsSection(day: day)
                }

                includePossibleToggleCard

                if let day = viewModel.activeDay {
                    AddressesTimelineCard(
                        day: day,
                        addressesCount: viewModel.addresses.count,
                        includePossible: viewModel.includePossible,
                        onToggleInclude: { id in
                            viewModel.toggleIncludeInCommon(id: id)
                        },
                        onSelectAddress: { schedule in
                            selectedAddressDetail = schedule
                        },
                        onAddAddress: {
                            showAddAddressSheet = true
                        }
                    )
                } else {
                    loadingAddressesPlaceholder
                }

                if let fetchedAt = viewModel.payload?.fetchedAt {
                    footerNote(fetchedAt: fetchedAt)
                }
            }
            .padding(.horizontal, DesignTokens.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable {
            await viewModel.refresh()
        }
    }

    private var headerRow: some View {
        let titleText = viewModel.addresses.count == 1 ? "Світло" : "Спільне світло"
        let dateText = viewModel.activeDay?.fullDateLabelUk ?? fallbackDateText()

        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(titleText)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(DesignTokens.cardDark)
                Text(dateText)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
            }

            Spacer()

            Button {
                showNotificationsSheet = true
            } label: {
                Image(systemName: (viewModel.notifyBeforeStart || viewModel.notifyBeforeEnd) ? "bell.badge.fill" : "bell")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(DesignTokens.cardDark)
                    .frame(width: DesignTokens.minTouchTarget, height: DesignTokens.minTouchTarget)
                    .background(DesignTokens.whiteSurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Сповіщення")
        }
    }

    private var daySegmentedPicker: some View {
        HStack(spacing: 4) {
            ForEach(DayKey.allCases) { day in
                let isSelected = viewModel.selectedDay == day
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        viewModel.selectedDay = day
                    }
                } label: {
                    Text(day.titleUk)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : DesignTokens.cardDark)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            isSelected ? DesignTokens.cardDark : Color.clear,
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color.white.opacity(0.6), in: Capsule())
    }

    private func errorBanner(message: String) -> some View {
        let timeStr = viewModel.payload.map { formatKyivTime($0.fetchedAt) }

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(message)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                if let timeStr {
                    Text("Показуємо графік від \(timeStr)")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.mutedTextOnDark)
                }
            }

            Spacer()

            Button {
                Task { await viewModel.refresh() }
            } label: {
                Text("Повторити")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DesignTokens.cardDark)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DesignTokens.whiteSurface, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: - Hero Dark Card with 48-Tick Ring

    private var heroDarkCard: some View {
        let day = viewModel.activeDay
        let isLoadingInitial = viewModel.isLoading && day == nil
        let mask = day?.commonHalfHourMask(includePossible: viewModel.includePossible) ?? Array(repeating: false, count: 48)
        let nowMin = (viewModel.selectedDay == .today && !isLoadingInitial) ? day?.currentStatus?.nowMin : nil
        let isPowerOn = viewModel.isPowerOnNowForBackground

        return VStack(spacing: 16) {
            // Top status row
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isPowerOn ? DesignTokens.yellowScale : Color.white.opacity(0.14))
                        .frame(width: 36, height: 36)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(isPowerOn ? DesignTokens.cardDark : Color.white.opacity(0.55))
                }

                Text(heroTopHeadline(day: day, isLoadingInitial: isLoadingInitial))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            // 48-tick radial dial
            RadialRingView(
                halfHourOnMask: isLoadingInitial ? Array(repeating: false, count: 48) : mask,
                nowMin: nowMin
            ) {
                heroCenterContent(day: day, isLoadingInitial: isLoadingInitial)
            }

            // Bottom 2 stat tiles (shown when schedules are valid)
            if !isLoadingInitial,
               let day,
               !day.hasInsufficientSelection,
               day.emergencyNames.isEmpty,
               day.hasAllSchedules {
                heroBottomTiles(day: day)
            }
        }
        .padding(18)
        .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: DesignTokens.radiusCard, style: .continuous))
    }

    private func heroTopHeadline(day: DayComparison?, isLoadingInitial: Bool) -> String {
        if isLoadingInitial {
            return "Завантажуємо графіки"
        }
        guard let day else {
            return "Очікуємо дані"
        }
        if day.hasInsufficientSelection {
            return "Позначте від 2 адрес"
        }
        if !day.emergencyNames.isEmpty {
            return "У \(day.emergencyNames.joined(separator: ", ")) екстрені відключення"
        }
        if !day.hasAllSchedules {
            return day.dayKey == .tomorrow ? "Графік на завтра" : "Очікується графік"
        }

        let isSingle = day.people.count == 1
        if day.dayKey == .tomorrow {
            if isSingle {
                return "Завтра за графіком світло буде"
            }
            return day.selectedCount == 2
                ? "Завтра за графіком світло буде на обох адресах"
                : "Завтра за графіком світло буде на всіх адресах"
        }

        let hasPower = day.currentStatus?.hasPowerNow(includePossible: viewModel.includePossible) ?? false
        if hasPower {
            if isSingle {
                return "За графіком світло є"
            }
            return day.selectedCount == 2
                ? "За графіком світло є на обох адресах"
                : "За графіком світло є на всіх адресах"
        } else {
            return isSingle ? "За графіком світла немає" : "За графіком спільного світла немає"
        }
    }

    @ViewBuilder
    private func heroCenterContent(day: DayComparison?, isLoadingInitial: Bool) -> some View {
        if isLoadingInitial {
            Text("•••")
                .font(.system(size: 46, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
        } else if let day {
            if day.hasInsufficientSelection {
                VStack(spacing: 4) {
                    Text("Оберіть\nадреси")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("Мінімум 2 нижче")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.mutedTextOnDark)
                }
            } else if !day.emergencyNames.isEmpty {
                VStack(spacing: 4) {
                    Text("Графіки не\nдіють")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("Покажемо, щойно\nповернуться")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.mutedTextOnDark)
                        .multilineTextAlignment(.center)
                }
            } else if !day.hasAllSchedules {
                VStack(spacing: 4) {
                    Text("Даних\nнемає")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("Зʼявиться тут сам")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.mutedTextOnDark)
                }
            } else if day.dayKey == .tomorrow {
                let total = day.totalTargetMinutes(includePossible: viewModel.includePossible)
                VStack(spacing: 4) {
                    Text(ScheduleFormatter.formatDurationUk(total))
                        .font(.system(size: 32, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text("за добу")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.mutedTextOnDark)
                }
            } else if let cs = day.currentStatus {
                let isOn = cs.hasPowerNow(includePossible: viewModel.includePossible)
                if isOn, let active = cs.currentWindow(includePossible: viewModel.includePossible) {
                    VStack(spacing: 2) {
                        Text("до")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(DesignTokens.yellowScale)
                        Text(ScheduleFormatter.formatMinutes(active.endMin))
                            .font(.system(size: 48, weight: .bold).monospacedDigit())
                            .foregroundStyle(DesignTokens.yellowScale)
                        Text("ще \(ScheduleFormatter.formatDurationUk(active.endMin - cs.nowMin))")
                            .font(.system(size: 13, weight: .regular).monospacedDigit())
                            .foregroundStyle(DesignTokens.mutedTextOnDark)
                    }
                } else if let next = cs.nextWindow(includePossible: viewModel.includePossible) {
                    VStack(spacing: 2) {
                        Text("буде о")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(DesignTokens.mutedTextOnDark)
                        Text(ScheduleFormatter.formatMinutes(next.startMin))
                            .font(.system(size: 48, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                        Text("через \(ScheduleFormatter.formatDurationUk(next.startMin - cs.nowMin))")
                            .font(.system(size: 13, weight: .regular).monospacedDigit())
                            .foregroundStyle(DesignTokens.mutedTextOnDark)
                    }
                } else {
                    Text("На сьогодні\nвсе")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }

    private func heroBottomTiles(day: DayComparison) -> some View {
        let windows = day.targetWindows(includePossible: viewModel.includePossible)
        let total = day.totalTargetMinutes(includePossible: viewModel.includePossible)

        return HStack(spacing: 10) {
            if day.dayKey == .today {
                let nextWin = day.currentStatus?.nextWindow(includePossible: viewModel.includePossible)
                heroStatTile(
                    title: "Разом за добу",
                    value: ScheduleFormatter.formatDurationUk(total)
                )
                heroStatTile(
                    title: "Наступне вікно",
                    value: nextWin?.formattedInterval ?? "Немає"
                )
            } else {
                heroStatTile(
                    title: "Перше вікно",
                    value: windows.first?.formattedInterval ?? "Немає"
                )
                heroStatTile(
                    title: "Усього вікон",
                    value: "\(windows.count)"
                )
            }
        }
    }

    private func heroStatTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(DesignTokens.mutedTextOnDark)
            Text(value)
                .font(.system(size: 17, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(DesignTokens.cardDarkTile, in: RoundedRectangle(cornerRadius: DesignTokens.radiusInnerTile, style: .continuous))
    }

    // MARK: - Common Windows 2-Column Grid

    @ViewBuilder
    private func commonWindowsSection(day: DayComparison) -> some View {
        let windows = day.targetWindows(includePossible: viewModel.includePossible)
        let nowMin = day.currentStatus?.nowMin

        VStack(alignment: .leading, spacing: 10) {
            Text("Спільні вікна")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(DesignTokens.cardDark)

            if day.hasInsufficientSelection {
                emptyWindowsBanner(text: "Позначте від 2 адрес")
            } else if !day.emergencyNames.isEmpty || !day.hasAllSchedules {
                emptyWindowsBanner(text: "Даних немає")
            } else if windows.isEmpty {
                emptyWindowsBanner(text: "Спільних вікон немає")
            } else {
                let columns = [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ]
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(windows) { window in
                        windowTile(window: window, dayKey: day.dayKey, nowMin: nowMin)
                    }
                }
            }
        }
    }

    private func emptyWindowsBanner(text: String) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(DesignTokens.mutedTextOnLight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(Color.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func windowTile(window: TimeRange, dayKey: DayKey, nowMin: Int?) -> some View {
        let isPast: Bool
        let isActive: Bool

        if dayKey == .today, let nowMin {
            isPast = window.endMin <= nowMin
            isActive = nowMin >= window.startMin && nowMin < window.endMin
        } else {
            isPast = false
            isActive = false
        }

        let tag: String = {
            if dayKey == .tomorrow { return "Завтра" }
            if isPast { return "Минуло" }
            if isActive { return "Зараз" }
            return "Далі"
        }()

        let tileBg: Color = {
            if isActive { return DesignTokens.cardDark }
            if isPast { return Color.white.opacity(0.45) }
            return DesignTokens.whiteSurface
        }()

        let primaryTextColor: Color = isActive ? .white : (isPast ? DesignTokens.cardDark.opacity(0.55) : DesignTokens.cardDark)
        let secondaryTextColor: Color = isActive ? Color.white.opacity(0.65) : DesignTokens.mutedTextOnLight

        return VStack(alignment: .leading, spacing: 4) {
            Text(tag)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(secondaryTextColor)
            Text(window.formattedInterval)
                .font(.system(size: 17, weight: .bold).monospacedDigit())
                .foregroundStyle(primaryTextColor)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(window.formattedDuration)
                .font(.system(size: 13, weight: .regular).monospacedDigit())
                .foregroundStyle(secondaryTextColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(tileBg, in: RoundedRectangle(cornerRadius: DesignTokens.radiusTile, style: .continuous))
    }

    // MARK: - Toggle Row

    private var includePossibleToggleCard: some View {
        Toggle(isOn: $viewModel.includePossible) {
            Text("Рахувати можливі відключення як світло")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(DesignTokens.cardDark)
        }
        .tint(DesignTokens.cardDark)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: DesignTokens.radiusTile, style: .continuous))
    }

    private var loadingAddressesPlaceholder: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Адреси")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(DesignTokens.cardDark)
                Spacer()
                Text("\(viewModel.addresses.count) з \(ScheduleConstants.maxAddresses)")
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
            }
            ForEach(0..<min(2, viewModel.addresses.count), id: \.self) { _ in
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.06))
                    .frame(height: 44)
            }
        }
        .padding(18)
        .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: DesignTokens.radiusCard, style: .continuous))
    }

    private func footerNote(fetchedAt: Date) -> some View {
        Text("Оновлено о \(formatKyivTime(fetchedAt)). Час київський. Графік може змінитися, а фактичне відключення з ним не завжди збігається.")
            .font(.system(size: 12))
            .foregroundStyle(DesignTokens.mutedTextOnLight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private func formatKyivTime(_ date: Date) -> String {
        ScheduleFormatter.kyivDateParts(from: date).nowFormatted
    }

    private func fallbackDateText() -> String {
        let todayStr = ScheduleFormatter.kyivDateParts().dateStr
        let targetStr = viewModel.selectedDay == .today ? todayStr : ScheduleFormatter.addDays(to: todayStr, days: 1)
        return ScheduleFormatter.formatFullWeekdayDateUk(targetStr)
    }
}
