import SwiftUI

struct DayForecastDetailView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .largeTitle) private var heroTempSize: CGFloat = 36

    @State private var selectedHour: HourlyForecastItem?
    @State private var isScrolled = false

    let day: DailyForecastItem

    private let scrollSpace = "dayDetailScroll"

    private var hasDaytime: Bool {
        day.daytimeHigh != nil
    }

    private func computeMatchingHours() -> [HourlyForecastItem] {
        guard let hourly = store.hourly.value, !hourly.isEmpty else { return [] }
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: day.date)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return []
        }
        return hourly.filter { $0.date >= dayStart && $0.date < dayEnd }
    }

    var body: some View {
        let matchingHours = computeMatchingHours()

        ZStack(alignment: .top) {
            WeatherBackdrop(
                style: .forConditions(day.daytimeCondition, isDaytime: hasDaytime)
            )

            scrollContent(matchingHours: matchingHours)
                .scrollIndicators(.hidden)
                .safeAreaInset(edge: .top, spacing: 0) {
                    DetailNavigationBar(
                        title: "Day Forecast",
                        backTitle: "Forecast",
                        isScrolled: isScrolled,
                        onBack: { dismiss() }
                    )
                }
        }
        .coordinateSpace(name: scrollSpace)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedHour) { hour in
            HourlyForecastDetailSheet(item: hour)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private func scrollContent(matchingHours: [HourlyForecastItem]) -> some View {
        let content = ScrollView {
            LazyVStack(spacing: WeatherTheme.sectionSpacing) {
                hero
                    .padding(.bottom, 10)

                if hasDaytime {
                    ForecastPeriodCard(
                        title: "Daytime",
                        description: day.daytimeDescription,
                        condition: day.daytimeCondition,
                        isDaytime: true,
                        temperatureLabel: "High",
                        temperature: day.daytimeHigh,
                        precipitationChance: day.daytimePrecipitationChance,
                        wind: day.windDescription,
                        unitSystem: store.unitSystem
                    )
                }

                if let nightDescription = day.nighttimeDescription {
                    ForecastPeriodCard(
                        title: "Overnight",
                        description: nightDescription,
                        condition: day.nighttimeCondition ?? .mostlyClear,
                        isDaytime: false,
                        temperatureLabel: "Low",
                        temperature: day.overnightLow,
                        precipitationChance: day.nighttimePrecipitationChance,
                        wind: day.nighttimeWindDescription,
                        unitSystem: store.unitSystem
                    )
                }

                if !matchingHours.isEmpty {
                    hoursCard(hours: matchingHours)
                }
            }
            .padding(.horizontal, WeatherTheme.horizontalPadding)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .background(alignment: .top) {
                if #unavailable(iOS 18.0) {
                    ScrollThresholdProbe(coordinateSpaceName: scrollSpace)
                }
            }
        }

        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top > 6
                } action: { _, scrolled in
                    isScrolled = scrolled
                }
        } else {
            content
                .onPreferenceChange(IsScrolledPreferenceKey.self) { scrolled in
                    isScrolled = scrolled
                }
        }
    }

    private var hero: some View {
        let dayName = hasDaytime || !Calendar.autoupdatingCurrent.isDateInToday(day.date)
            ? day.date.formatted(.dateTime.weekday(.wide))
            : "Tonight"

        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    heroTitleBlock(dayName: dayName)

                    HStack(spacing: 20) {
                        if hasDaytime {
                            heroTemperature(day.daytimeHigh, label: "High", alignment: .leading)
                        }
                        heroTemperature(day.overnightLow, label: "Low", alignment: .leading)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    heroTitleBlock(dayName: dayName)

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 8) {
                        if hasDaytime {
                            heroTemperature(day.daytimeHigh, label: "High", alignment: .trailing)
                        }
                        heroTemperature(day.overnightLow, label: "Low", alignment: .trailing)
                    }
                }
            }
        }
        .foregroundStyle(WeatherTheme.heroText)
        .heroTextShadow()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private func heroTitleBlock(dayName: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(dayName),\n\(day.date.formatted(.dateTime.month(.wide).day()))")
                .font(.largeTitle.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text(day.daytimeCondition.displayName(isDaytime: hasDaytime))
                .font(.title3.weight(.semibold))
        }
    }

    private func heroTemperature(
        _ value: Double?,
        label: String,
        alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(WeatherFormatters.temperature(value, unitSystem: store.unitSystem))
                .font(.system(size: heroTempSize, weight: .semibold))
                .monospacedDigit()

            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(WeatherTheme.heroSecondaryText)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            value != nil
                ? "\(label) \(WeatherFormatters.temperature(value, unitSystem: store.unitSystem))"
                : "\(label) unavailable"
        )
    }

    private func hoursCard(hours: [HourlyForecastItem]) -> some View {
        let daylightWindow = WeatherDaylight.Window(solar: store.solarEvents.value)

        return WeatherCard(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Hours")
                    .padding(.horizontal, 4)
                    .padding(.bottom, 4)

                ForEach(hours) { hour in
                    let isDaytime = daylightWindow.isDaytime(hour.date)
                    Button {
                        selectedHour = hour
                    } label: {
                        DayHourRow(
                            item: hour,
                            isDaytime: isDaytime,
                            unitSystem: store.unitSystem
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens hour details")
                }
            }
        }
    }
}

private struct IsScrolledPreferenceKey: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = nextValue()
    }
}

private struct ScrollThresholdProbe: View {
    let coordinateSpaceName: String
    @State private var restingMinY: CGFloat?

    var body: some View {
        GeometryReader { proxy in
            let minY = proxy.frame(in: .named(coordinateSpaceName)).minY
            let resting = restingMinY ?? minY
            Color.clear
                .preference(key: IsScrolledPreferenceKey.self, value: minY < resting - 6)
                .onAppear {
                    if restingMinY == nil {
                        restingMinY = minY
                    }
                }
        }
    }
}

private struct DetailNavigationBar: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let title: String
    let backTitle: String
    let isScrolled: Bool
    let onBack: () -> Void

    private var foreground: Color {
        isScrolled ? WeatherTheme.primaryText : WeatherTheme.heroText
    }

    private var usesCompactBar: Bool {
        dynamicTypeSize >= .xxLarge
    }

    var body: some View {
        Group {
            if usesCompactBar {
                HStack(spacing: 8) {
                    backButton(showsTitle: !dynamicTypeSize.isAccessibilitySize)

                    Text(title)
                        .font(.headline)
                        .foregroundStyle(foreground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: 0)
                }
            } else {
                ZStack {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(foreground)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)

                    HStack {
                        backButton(showsTitle: true)
                        Spacer()
                    }
                }
            }
        }
        .shadow(color: isScrolled ? .clear : WeatherTheme.skyScrim.opacity(0.35), radius: 6, y: 1)
        .padding(.horizontal, WeatherTheme.horizontalPadding)
        .frame(minHeight: 44)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(WeatherTheme.divider)
                        .frame(height: 1)
                }
                .ignoresSafeArea(edges: .top)
                .opacity(isScrolled ? 1 : 0)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isScrolled)
    }

    private func backButton(showsTitle: Bool) -> some View {
        Button(action: onBack) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                if showsTitle {
                    Text(backTitle)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isScrolled ? WeatherTheme.accent : WeatherTheme.heroText)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Back to \(backTitle)")
    }
}

private struct ForecastPeriodCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let description: String
    let condition: WeatherCondition
    let isDaytime: Bool
    let temperatureLabel: String
    let temperature: Double?
    let precipitationChance: Double?
    let wind: String?
    let unitSystem: WeatherUnitSystem

    private var stacksFacts: Bool {
        dynamicTypeSize >= .xLarge
    }

    var body: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(WeatherTheme.primaryText)

                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(WeatherTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    ConditionIcon(
                        condition: condition,
                        isDaytime: isDaytime,
                        size: 44,
                        precipitationChance: precipitationChance
                    )
                }

                Divider()
                    .overlay(WeatherTheme.divider)

                if stacksFacts {
                    VStack(alignment: .leading, spacing: 10) {
                        temperatureFact
                        horizontalDivider
                        precipitationFact
                        if let wind {
                            horizontalDivider
                            windFact(wind)
                        }
                    }
                } else {
                    HStack(spacing: 0) {
                        temperatureFact
                        verticalDivider
                        precipitationFact
                        if let wind {
                            verticalDivider
                            windFact(wind)
                                .layoutPriority(1)
                        }
                    }
                }
            }
        }
    }

    private var temperatureFact: some View {
        ForecastFact(
            label: temperatureLabel,
            accessibilityLabel: temperatureLabel,
            value: WeatherFormatters.temperature(temperature, unitSystem: unitSystem),
            accessibilityValue: temperature.map {
                WeatherFormatters.temperature($0, unitSystem: unitSystem)
            } ?? "unavailable",
            icon: nil,
            isStacked: stacksFacts
        )
    }

    private var precipitationFact: some View {
        ForecastFact(
            label: "Precip",
            accessibilityLabel: "Precipitation chance",
            value: WeatherFormatters.percent(precipitationChance),
            accessibilityValue: precipitationChance.map(WeatherFormatters.percent) ?? "unavailable",
            icon: nil,
            isStacked: stacksFacts
        )
    }

    private func windFact(_ wind: String) -> some View {
        ForecastFact(
            label: "Wind",
            accessibilityLabel: "Wind",
            value: wind,
            accessibilityValue: wind,
            icon: "wind",
            isStacked: stacksFacts
        )
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(WeatherTheme.divider)
            .frame(width: 1, height: 36)
            .padding(.horizontal, 10)
    }

    private var horizontalDivider: some View {
        Divider()
            .overlay(WeatherTheme.divider)
    }
}

private struct ForecastFact: View {
    let label: String
    let accessibilityLabel: String
    let value: String
    let accessibilityValue: String
    let icon: String?
    let isStacked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(WeatherTheme.secondaryText)

            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.subheadline)
                        .foregroundStyle(WeatherTheme.accent)
                        .accessibilityHidden(true)
                }

                Text(value)
                    .font(.headline)
                    .foregroundStyle(WeatherTheme.primaryText)
                    .lineLimit(isStacked ? 2 : 1)
                    .minimumScaleFactor(isStacked ? 0.85 : 0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(accessibilityLabel), \(accessibilityValue)")
    }
}

private struct DayHourRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 56
    @ScaledMetric(relativeTo: .subheadline) private var tempWidth: CGFloat = 44

    let item: HourlyForecastItem
    let isDaytime: Bool
    let unitSystem: WeatherUnitSystem

    private var timeText: String {
        WeatherFormatters.hourLabel(item.date)
    }

    private var tempText: String {
        WeatherFormatters.temperature(item.temperature, unitSystem: unitSystem)
    }

    private var conditionName: String {
        item.condition.displayName(isDaytime: isDaytime)
    }

    private var accessibilitySummary: String {
        let precipText = item.precipitationChance.map(WeatherFormatters.percent) ?? "unavailable"
        return "\(timeText), \(conditionName), \(tempText), precipitation chance \(precipText)"
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Text(timeText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(WeatherTheme.primaryText)

                        Spacer(minLength: 8)

                        ConditionIcon(
                            condition: item.condition,
                            isDaytime: isDaytime,
                            size: 22,
                            precipitationChance: item.precipitationChance
                        )

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(WeatherTheme.tertiaryText)
                            .accessibilityHidden(true)
                    }

                    HStack(spacing: 14) {
                        Text(tempText)
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(WeatherTheme.primaryText)

                        PrecipitationChanceLabel(chance: item.precipitationChance, showsIcon: true)
                            .foregroundStyle(WeatherTheme.secondaryText)
                            .font(.subheadline.weight(.medium))
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Text(timeText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(WeatherTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(minWidth: timeWidth, alignment: .leading)

                    ConditionIcon(
                        condition: item.condition,
                        isDaytime: isDaytime,
                        size: 20,
                        precipitationChance: item.precipitationChance
                    )
                    .frame(width: 28)

                    Text(tempText)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(WeatherTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(minWidth: tempWidth, alignment: .leading)

                    PrecipitationChanceLabel(chance: item.precipitationChance, showsIcon: false)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .font(.caption.weight(.medium))

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WeatherTheme.tertiaryText)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .weatherInsetSurface(cornerRadius: 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }
}
