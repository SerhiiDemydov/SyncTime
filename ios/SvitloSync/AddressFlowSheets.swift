import SwiftUI

struct AddAddressWizardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (_ name: String, _ city: UkraineCityItem, _ group: String) -> Void

    @State private var step: Int = 1
    @State private var searchText: String = ""
    @State private var pendingCustomCityName: String? = nil
    @State private var selectedCity: UkraineCityItem? = nil
    @State private var selectedGroup: String = "1.1"
    @State private var addressName: String = ""

    private let quickNames = ["Дім", "Робота", "Батьки", "Дача"]

    private var filteredCities: [UkraineCityItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return UkraineCatalog.cities }
        return UkraineCatalog.cities.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            $0.oblast.localizedCaseInsensitiveContains(q)
        }
    }

    private var showCustomCityRow: Bool {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return false }
        return !UkraineCatalog.cities.contains { $0.name.compare(q, options: .caseInsensitive) == .orderedSame }
    }

    var body: some View {
        ZStack {
            DesignTokens.bgPowerOff.ignoresSafeArea()

            VStack(spacing: 0) {
                // Custom Sheet Header
                HStack(spacing: 12) {
                    if step > 1 || pendingCustomCityName != nil {
                        Button {
                            if pendingCustomCityName != nil {
                                pendingCustomCityName = nil
                            } else if step > 1 {
                                step -= 1
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DesignTokens.cardDark)
                                .frame(width: 40, height: 40)
                                .background(DesignTokens.whiteSurface, in: Circle())
                        }
                        .accessibilityLabel("Назад")
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(headerTitle)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(DesignTokens.cardDark)
                        Text(headerSubtitle)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(DesignTokens.mutedTextOnLight)
                    }

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                            .frame(width: 40, height: 40)
                            .background(DesignTokens.whiteSurface, in: Circle())
                    }
                    .accessibilityLabel("Закрити")
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                if let customCity = pendingCustomCityName {
                    oblastPickerView(for: customCity)
                } else if step == 1 {
                    cityPickerStep
                } else if step == 2 {
                    groupPickerStep
                } else {
                    nameStep
                }
            }
        }
        .presentationCornerRadius(DesignTokens.radiusSheet)
    }

    private var headerTitle: String {
        if pendingCustomCityName != nil { return "Оберіть область" }
        switch step {
        case 1: return "Оберіть місто"
        case 2: return "Оберіть групу"
        default: return "Назвіть адресу"
        }
    }

    private var headerSubtitle: String {
        if let custom = pendingCustomCityName {
            return "Для населеного пункту «\(custom)»"
        }
        switch step {
        case 1: return "Крок 1 з 3"
        case 2: return "Крок 2 з 3, \(selectedCity?.name ?? "")"
        default: return "Крок 3 з 3"
        }
    }

    private var cityPickerStep: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                TextField("Місто, селище або село", text: $searchText)
                    .font(.system(size: 16))
                    .foregroundStyle(DesignTokens.cardDark)
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.black.opacity(0.3))
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 16)

            ScrollView {
                LazyVStack(spacing: 0) {
                    if showCustomCityRow {
                        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                        Button {
                            pendingCustomCityName = q
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Додати «\(q)»")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(DesignTokens.cardDark)
                                    Text("Обрати область і групу вручну")
                                        .font(.system(size: 13))
                                        .foregroundStyle(DesignTokens.mutedTextOnLight)
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(DesignTokens.cardDark)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if !filteredCities.isEmpty {
                            Divider().padding(.leading, 16)
                        }
                    }

                    ForEach(Array(filteredCities.enumerated()), id: \.element.id) { index, city in
                        Button {
                            selectCity(city)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(city.name)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(DesignTokens.cardDark)
                                    Text(city.oblast)
                                        .font(.system(size: 13))
                                        .foregroundStyle(DesignTokens.mutedTextOnLight)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.black.opacity(0.3))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < filteredCities.count - 1 {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
        }
    }

    private func oblastPickerView(for customCityName: String) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(UkraineCatalog.oblasts.enumerated()), id: \.element.id) { index, option in
                    Button {
                        let item = UkraineCityItem(name: customCityName, oblast: option.oblast, source: option.source)
                        pendingCustomCityName = nil
                        selectCity(item)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.oblast)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(DesignTokens.cardDark)
                                Text(option.source.operatorNameUk)
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.black.opacity(0.3))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < UkraineCatalog.oblasts.count - 1 {
                        Divider().padding(.leading, 16)
                    }
                }
            }
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
    }

    private var groupPickerStep: some View {
        let city = selectedCity ?? UkraineCatalog.cities[0]
        let groups = city.source.availableGroups
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: groups.count > 12 ? 6 : 4)

        return ScrollView {
            VStack(spacing: 14) {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(groups, id: \.self) { grp in
                        let isSelected = grp == selectedGroup
                        Button {
                            selectedGroup = grp
                            step = 3
                        } label: {
                            Text(grp)
                                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                                .foregroundStyle(isSelected ? .white : DesignTokens.cardDark)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    isSelected ? DesignTokens.cardDark : DesignTokens.whiteSurface,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Yellow Hint Card
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(DesignTokens.cardDark)
                            .frame(width: 26, height: 26)
                        Text("?")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Не знаєте групу?")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                        Text(city.source.hintTextUk)
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.cardDark.opacity(0.82))
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(DesignTokens.bgPowerOn, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private var nameStep: some View {
        let city = selectedCity ?? UkraineCatalog.cities[0]

        return VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Назва")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)

                TextField("Наприклад, Практична, 1", text: $addressName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(DesignTokens.cardDark)
                    .submitLabel(.done)

                HStack(spacing: 8) {
                    ForEach(quickNames, id: \.self) { chip in
                        let active = addressName.trimmingCharacters(in: .whitespacesAndNewlines) == chip
                        Button {
                            addressName = chip
                        } label: {
                            Text(chip)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(active ? .white : DesignTokens.cardDark)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    active ? DesignTokens.cardDark : Color.black.opacity(0.06),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(18)
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 16)

            VStack(spacing: 0) {
                Button {
                    step = 1
                } label: {
                    HStack {
                        Text("Місто")
                            .font(.system(size: 16))
                            .foregroundStyle(DesignTokens.mutedTextOnLight)
                        Spacer()
                        Text(city.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.3))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 18)

                Button {
                    step = 2
                } label: {
                    HStack {
                        Text("Група")
                            .font(.system(size: 16))
                            .foregroundStyle(DesignTokens.mutedTextOnLight)
                        Spacer()
                        Text(selectedGroup)
                            .font(.system(size: 16, weight: .semibold).monospacedDigit())
                            .foregroundStyle(DesignTokens.cardDark)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.3))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 16)

            Spacer()

            Button {
                let finalName = addressName.trimmingCharacters(in: .whitespacesAndNewlines)
                onAdd(finalName.isEmpty ? city.name : finalName, city, selectedGroup)
                dismiss()
            } label: {
                Text("Додати адресу")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: DesignTokens.primaryButtonHeight)
                    .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func selectCity(_ city: UkraineCityItem) {
        selectedCity = city
        let groups = city.source.availableGroups
        if !groups.contains(selectedGroup), let first = groups.first {
            selectedGroup = first
        }
        step = 2
    }
}

struct AddressDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let schedule: PersonDaySchedule
    let dayKey: DayKey
    let nowMin: Int?
    let includePossible: Bool
    let onUpdate: (PersonConfig) -> Void
    let onDelete: (String) -> Void

    @State private var showEditSheet = false
    @State private var showDeleteConfirm = false

    var body: some View {
        ZStack {
            DesignTokens.bgPowerOff.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text(schedule.person.name)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(DesignTokens.cardDark)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                            .frame(width: 40, height: 40)
                            .background(DesignTokens.whiteSurface, in: Circle())
                    }
                    .accessibilityLabel("Закрити")
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                ScrollView {
                    VStack(spacing: 14) {
                        // Top dark card with 24h mini bar
                        darkSummaryCard

                        // Outages list
                        outagesListCard

                        // Metadata rows
                        metadataCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }

                // Bottom actions: Видалити & Змінити
                HStack(spacing: 10) {
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        Text("Видалити")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DesignTokens.destructiveRed)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showEditSheet = true
                    } label: {
                        Text("Змінити")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .presentationCornerRadius(DesignTokens.radiusSheet)
        .sheet(isPresented: $showEditSheet) {
            EditAddressSheet(person: schedule.person) { updated in
                onUpdate(updated)
                dismiss()
            }
        }
        .alert("Видалити «\(schedule.person.name)»?", isPresented: $showDeleteConfirm) {
            Button("Скасувати", role: .cancel) {}
            Button("Видалити", role: .destructive) {
                onDelete(schedule.person.id)
                dismiss()
            }
        } message: {
            if schedule.person.includeInCommon {
                Text("Вона входить у спільне світло. Після видалення позначте іншу адресу.")
            }
        }
    }

    private var darkSummaryCard: some View {
        let onMins = includePossible ? (schedule.totalOnMinutes + schedule.totalPossibleMinutes) : schedule.totalOnMinutes

        return VStack(alignment: .leading, spacing: 10) {
            Text(statusHeadline)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)

            Text(
                schedule.status == .scheduleApplies
                    ? "\(ScheduleFormatter.formatDurationUk(onMins)) зі світлом за добу"
                    : (schedule.status == .emergencyShutdowns ? "Екстрені відключення — графіки не діють" : "Графік для цієї доби відсутній")
            )
            .font(.system(size: 14))
            .foregroundStyle(DesignTokens.mutedTextOnDark)

            ScrubTimelineBarView(
                segments: schedule.status == .scheduleApplies ? schedule.segments : [],
                nowMin: nowMin,
                barHeight: 16
            )

            HStack {
                ForEach([0, 3, 6, 9, 12, 15, 18, 21, 24], id: \.self) { h in
                    Text(String(format: "%02d", h))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(DesignTokens.mutedTextOnDark)
                    if h < 24 { Spacer() }
                }
            }
        }
        .padding(18)
        .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var statusHeadline: String {
        if schedule.status == .emergencyShutdowns { return "Екстрені відключення" }
        guard schedule.status == .scheduleApplies else { return "Даних немає" }
        guard let nowMin else {
            return "Графік на \(dayKey == .today ? "сьогодні" : "завтра")"
        }

        let mins = ScheduleEngine.expandSegmentsToMinutes(schedule.segments)
        let clamped = max(0, min(1439, nowMin))
        let isOn = mins[clamped] == .on || (includePossible && mins[clamped] == .possible)

        var endMin = 1440
        if clamped + 1 < 1440 {
            for m in (clamped + 1)..<1440 {
                let mOn = mins[m] == .on || (includePossible && mins[m] == .possible)
                if mOn != isOn {
                    endMin = m
                    break
                }
            }
        }
        let endStr = ScheduleFormatter.formatMinutes(endMin)
        return isOn ? "Світло є до \(endStr)" : "Світла немає до \(endStr)"
    }

    private var outagesListCard: some View {
        let relevantOutages = schedule.segments.filter { $0.state == .off || $0.state == .possible }

        return VStack(alignment: .leading, spacing: 12) {
            Text(dayKey == .today ? "Відключення сьогодні" : "Відключення завтра")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(DesignTokens.cardDark)

            if schedule.status == .emergencyShutdowns {
                Text("Графіки не діють")
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
            } else if schedule.status != .scheduleApplies {
                Text("Графік очікується")
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
            } else if relevantOutages.isEmpty {
                Text("Планових відключень немає")
                    .font(.system(size: 15))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(relevantOutages.enumerated()), id: \.element.id) { idx, seg in
                        HStack(spacing: 10) {
                            if seg.state == .off {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(DesignTokens.cardDark)
                                    .frame(width: 18, height: 10)
                            } else {
                                DiagonalHatchPattern()
                                    .frame(width: 18, height: 10)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.25), lineWidth: 0.7))
                            }

                            Text(seg.formattedInterval)
                                .font(.system(size: 16, weight: .semibold).monospacedDigit())
                                .foregroundStyle(DesignTokens.cardDark)

                            if seg.state == .possible {
                                Text("можливе")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                            }

                            Spacer()

                            Text(seg.formattedDuration)
                                .font(.system(size: 14).monospacedDigit())
                                .foregroundStyle(DesignTokens.mutedTextOnLight)
                        }
                        .padding(.vertical, 10)

                        if idx < relevantOutages.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private var metadataCard: some View {
        VStack(spacing: 0) {
            metaRow(title: "Місто", value: schedule.person.city)
            Divider()
            metaRow(title: "Група", value: schedule.person.group)
            Divider()
            metaRow(title: "Джерело графіка", value: schedule.person.regionLabel)
        }
        .padding(.horizontal, 18)
        .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func metaRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(DesignTokens.mutedTextOnLight)
            Spacer()
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DesignTokens.cardDark)
        }
        .padding(.vertical, 14)
    }
}

struct EditAddressSheet: View {
    @Environment(\.dismiss) private var dismiss
    let original: PersonConfig
    let onSave: (PersonConfig) -> Void

    @State private var name: String
    @State private var selectedCity: UkraineCityItem
    @State private var selectedGroup: String
    @State private var includeInCommon: Bool
    @State private var subView: SubView = .main
    @State private var citySearch: String = ""

    private enum SubView {
        case main, city, group
    }

    private let quickNames = ["Дім", "Робота", "Батьки", "Дача"]

    init(person: PersonConfig, onSave: @escaping (PersonConfig) -> Void) {
        self.original = person
        self.onSave = onSave
        _name = State(initialValue: person.name)
        _selectedCity = State(
            initialValue: UkraineCityItem(name: person.city, oblast: person.oblastLabel, source: person.source)
        )
        _selectedGroup = State(initialValue: person.group)
        _includeInCommon = State(initialValue: person.includeInCommon)
    }

    var body: some View {
        ZStack {
            DesignTokens.bgPowerOff.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if subView != .main {
                        Button {
                            subView = .main
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DesignTokens.cardDark)
                                .frame(width: 40, height: 40)
                                .background(DesignTokens.whiteSurface, in: Circle())
                        }
                    }

                    Text(subView == .main ? "Змінити адресу" : (subView == .city ? "Оберіть місто" : "Оберіть групу"))
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(DesignTokens.cardDark)

                    Spacer()

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                            .frame(width: 40, height: 40)
                            .background(DesignTokens.whiteSurface, in: Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                if subView == .main {
                    mainEditContent
                } else if subView == .city {
                    citySubPicker
                } else {
                    groupSubPicker
                }
            }
        }
        .presentationCornerRadius(DesignTokens.radiusSheet)
    }

    private var mainEditContent: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Назва")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.mutedTextOnLight)

                TextField("Назва адреси", text: $name)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(DesignTokens.cardDark)

                HStack(spacing: 8) {
                    ForEach(quickNames, id: \.self) { chip in
                        let active = name.trimmingCharacters(in: .whitespacesAndNewlines) == chip
                        Button {
                            name = chip
                        } label: {
                            Text(chip)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(active ? .white : DesignTokens.cardDark)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    active ? DesignTokens.cardDark : Color.black.opacity(0.06),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(18)
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 16)

            VStack(spacing: 0) {
                Button {
                    subView = .city
                } label: {
                    HStack {
                        Text("Місто")
                            .font(.system(size: 16))
                            .foregroundStyle(DesignTokens.mutedTextOnLight)
                        Spacer()
                        Text(selectedCity.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.3))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 18)

                Button {
                    subView = .group
                } label: {
                    HStack {
                        Text("Група")
                            .font(.system(size: 16))
                            .foregroundStyle(DesignTokens.mutedTextOnLight)
                        Spacer()
                        Text(selectedGroup)
                            .font(.system(size: 16, weight: .semibold).monospacedDigit())
                            .foregroundStyle(DesignTokens.cardDark)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.black.opacity(0.3))
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().padding(.leading, 18)

                Toggle(isOn: $includeInCommon) {
                    Text("Враховувати у спільному світлі")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(DesignTokens.cardDark)
                }
                .tint(DesignTokens.yellowScale)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .padding(.horizontal, 16)

            Spacer()

            Button {
                let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let updated = PersonConfig(
                    id: original.id,
                    name: finalName.isEmpty ? selectedCity.name : finalName,
                    city: selectedCity.name,
                    oblastLabel: selectedCity.oblast,
                    source: selectedCity.source,
                    group: selectedGroup,
                    regionLabel: selectedCity.source.operatorNameUk,
                    includeInCommon: includeInCommon
                )
                onSave(updated)
                dismiss()
            } label: {
                Text("Зберегти")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: DesignTokens.primaryButtonHeight)
                    .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private var citySubPicker: some View {
        let q = citySearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = q.isEmpty
            ? UkraineCatalog.cities
            : UkraineCatalog.cities.filter {
                $0.name.localizedCaseInsensitiveContains(q) ||
                $0.oblast.localizedCaseInsensitiveContains(q)
            }

        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(DesignTokens.mutedTextOnLight)
                TextField("Місто, селище або село", text: $citySearch)
                    .font(.system(size: 16))
                    .foregroundStyle(DesignTokens.cardDark)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, city in
                        Button {
                            selectedCity = city
                            if !city.source.availableGroups.contains(selectedGroup),
                               let first = city.source.availableGroups.first {
                                selectedGroup = first
                            }
                            subView = .main
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(city.name)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(DesignTokens.cardDark)
                                    Text(city.oblast)
                                        .font(.system(size: 13))
                                        .foregroundStyle(DesignTokens.mutedTextOnLight)
                                }
                                Spacer()
                                if city.name == selectedCity.name {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(DesignTokens.cardDark)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < matches.count - 1 {
                            Divider().padding(.leading, 16)
                        }
                    }
                }
                .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
        }
    }

    private var groupSubPicker: some View {
        let groups = selectedCity.source.availableGroups
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: groups.count > 12 ? 6 : 4)

        return ScrollView {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(groups, id: \.self) { grp in
                    let isSelected = grp == selectedGroup
                    Button {
                        selectedGroup = grp
                        subView = .main
                    } label: {
                        Text(grp)
                            .font(.system(size: 15, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? .white : DesignTokens.cardDark)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                isSelected ? DesignTokens.cardDark : DesignTokens.whiteSurface,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
    }
}
