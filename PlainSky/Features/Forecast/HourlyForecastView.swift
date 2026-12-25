import Charts
import SwiftUI

struct HourlyForecastView: View {
    @Environment(WeatherStore.self) private var store

    let items: [HourlyForecastItem]

    @State private var horizon: HourlyHorizon = .twentyFour
    @State private var selectedHour: HourlyForecastItem?

    private var visibleItems: [HourlyForecastItem] {
        Array(items.prefix(horizon.hourCount))
    }

    var body: some View {
        let hours = visibleItems

        VStack(spacing: 16) {
            HourlyTrendsCard(
                items: hours,
                unitSystem: store.unitSystem,
                horizon: $horizon
            )

            WeatherCard {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Hour by Hour")

                    HourlyDetailRows(
                        items: hours,
                        unitSystem: store.unitSystem,
                        solar: store.solarEvents.value,
                        onSelect: { selectedHour = $0 }
                    )
                }
            }
        }
        .sheet(item: $selectedHour) { hour in
            HourlyForecastDetailSheet(item: hour)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

private struct HourlyTrendsCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let items: [HourlyForecastItem]
    let unitSystem: WeatherUnitSystem
    @Binding var horizon: HourlyHorizon

    @State private var metric: HourlyMetric = .temperature

    private var xDomain: ClosedRange<Date>? {
        guard let first = items.first?.date, let last = items.last?.date, first < last else {
            return nil
        }
        return first...last
    }

    private var barXDomain: ClosedRange<Date>? {
        guard let first = items.first?.date, let last = items.last?.date, first < last else {
            return nil
        }
        return first.addingTimeInterval(-1800)...last.addingTimeInterval(1800)
    }

    var body: some View {
        WeatherCard {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(title: "Hourly Trends")

                Picker("Metric", selection: $metric) {
                    ForEach(HourlyMetric.allCases) { metric in
                        Text(metric.title).tag(metric)
                    }
                }
                .pickerStyle(.segmented)

                forecastChart

                horizonControl
            }
        }
    }

    @ViewBuilder
    private var horizonControl: some View {
        if dynamicTypeSize >= .xLarge {
            VStack(alignment: .leading, spacing: 8) {
                Text("Showing")
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.secondaryText)

                Picker("Range", selection: $horizon) {
                    ForEach(HourlyHorizon.allCases) { horizon in
                        Text(horizon.title).tag(horizon)
                    }
                }
                .pickerStyle(.segmented)
            }
        } else {
            HStack {
                Text("Showing")
                    .font(.caption)
                    .foregroundStyle(WeatherTheme.secondaryText)

                Spacer()

                Picker("Range", selection: $horizon) {
                    ForEach(HourlyHorizon.allCases) { horizon in
                        Text(horizon.title).tag(horizon)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 180)
            }
        }
    }

    @ViewBuilder
    private var forecastChart: some View {
        switch metric {
        case .temperature:
            temperatureChart
        case .precipitation:
            precipitationChart
        case .wind:
            windChart
        }
    }

    @ViewBuilder
    private var temperatureChart: some View {
        if items.isEmpty {
            chartUnavailable(
                message: "Temperature data unavailable for this range.",
                accessibilityLabel: "Temperature data unavailable for the next \(horizon.hourCount) hours."
            )
        } else {
            let values = items.map {
                WeatherFormatters.temperatureValue($0.temperature, unitSystem: unitSystem)
            }
            let yDomain = Self.temperatureYDomain(for: values)
            let symbolSize: CGFloat = horizon == .twentyFour ? 26 : 14

            Chart(items) { item in
                let value = WeatherFormatters.temperatureValue(
                    item.temperature,
                    unitSystem: unitSystem
                )

                LineMark(
                    x: .value("Time", item.date),
                    y: .value("Temperature", value)
                )
                .foregroundStyle(WeatherTheme.accent)
                .lineStyle(.init(lineWidth: 2.5))

                PointMark(
                    x: .value("Time", item.date),
                    y: .value("Temperature", value)
                )
                .foregroundStyle(WeatherTheme.accent)
                .symbolSize(symbolSize)
            }
            .chartYScale(domain: yDomain)
            .chartYAxisLabel(unitSystem.temperatureSymbol)
            .weatherChartXAxis(horizon: horizon)
            .weatherChartFrame()
            .accessibilityLabel(temperatureSummary(values: values))
        }
    }

    @ViewBuilder
    private var precipitationChart: some View {
        let samples = items.compactMap { item -> PrecipitationChartPoint? in
            guard let chance = item.precipitationChance, chance.isFinite else { return nil }
            return PrecipitationChartPoint(id: item.id, date: item.date, percent: chance * 100)
        }

        if samples.isEmpty {
            chartUnavailable(
                message: "Precipitation chance unavailable for this range.",
                accessibilityLabel: "Precipitation chance unavailable for the next \(horizon.hourCount) hours."
            )
        } else {
            Chart(samples) { sample in
                BarMark(
                    x: .value("Time", sample.date),
                    y: .value("Chance", sample.percent)
                )
                .foregroundStyle(WeatherTheme.accent.gradient)
                .cornerRadius(3)
            }
            .optionalChartXScale(domain: barXDomain)
            .chartYScale(domain: 0...100)
            .chartYAxisLabel("%")
            .weatherChartXAxis(horizon: horizon)
            .weatherChartFrame()
            .accessibilityLabel(precipitationSummary(samples: samples, totalCount: items.count))
        }
    }

    @ViewBuilder
    private var windChart: some View {
        let points = buildWindPoints()

        if points.isEmpty {
            chartUnavailable(
                message: "Wind speed unavailable for this range.",
                accessibilityLabel: "Wind speed unavailable for the next \(horizon.hourCount) hours."
            )
        } else {
            let maxSpeed = points.map(\.speed).max() ?? 10
            let upper = max(10, ceil((maxSpeed + 2) / 5) * 5)

            Chart(points) { point in
                if point.isIsolated {
                    PointMark(
                        x: .value("Time", point.date),
                        y: .value("Wind", point.speed)
                    )
                    .foregroundStyle(WeatherTheme.accent)
                    .symbolSize(26)
                } else {
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("Wind", point.speed),
                        series: .value("Segment", point.segmentID)
                    )
                    .foregroundStyle(WeatherTheme.accent)
                    .lineStyle(.init(lineWidth: 2.5))
                }
            }
            .optionalChartXScale(domain: xDomain)
            .chartYScale(domain: 0...upper)
            .chartYAxisLabel(unitSystem.windUnit)
            .weatherChartXAxis(horizon: horizon)
            .weatherChartFrame()
            .accessibilityLabel(windSummary(points: points, totalCount: items.count))
        }
    }

    private func chartUnavailable(message: String, accessibilityLabel: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.xyaxis.line")
                .font(.title3)
                .foregroundStyle(WeatherTheme.tertiaryText)
                .accessibilityHidden(true)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(WeatherTheme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .weatherInsetSurface(cornerRadius: 12)
        .weatherChartFrame()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private func buildWindPoints() -> [WindChartPoint] {
        var segments: [[(id: UUID, date: Date, speed: Double)]] = []
        var current: [(id: UUID, date: Date, speed: Double)] = []

        for item in items {
            if let speed = item.windSpeed, speed.isFinite {
                let displaySpeed = WeatherFormatters.windSpeedValue(speed, unitSystem: unitSystem)
                current.append((item.id, item.date, displaySpeed))
            } else if !current.isEmpty {
                segments.append(current)
                current = []
            }
        }
        if !current.isEmpty {
            segments.append(current)
        }

        var points: [WindChartPoint] = []
        for (segmentIndex, segment) in segments.enumerated() {
            let isolated = segment.count == 1
            for entry in segment {
                points.append(
                    WindChartPoint(
                        id: entry.id,
                        date: entry.date,
                        speed: entry.speed,
                        segmentID: segmentIndex,
                        isIsolated: isolated
                    )
                )
            }
        }
        return points
    }

    private static func temperatureYDomain(for values: [Double]) -> ClosedRange<Double> {
        guard let minVal = values.min(), let maxVal = values.max() else {
            return 0...100
        }
        let spread = maxVal - minVal
        let step: Double = spread > 35 ? 10 : (spread > 10 ? 5 : 2)
        let padding = max(step * 0.6, spread * 0.15)
        let lower = floor((minVal - padding) / step) * step
        let upper = ceil((maxVal + padding) / step) * step
        if lower == upper {
            return (lower - step)...(upper + step)
        }
        return lower...upper
    }

    private func temperatureSummary(values: [Double]) -> String {
        guard let minVal = values.min(), let maxVal = values.max() else {
            return "Temperature trend unavailable."
        }
        let low = Int(minVal.rounded())
        let high = Int(maxVal.rounded())
        return "Temperature trend over the next \(horizon.hourCount) hours, " +
            "ranging from \(low)\(unitSystem.temperatureSymbol) to \(high)\(unitSystem.temperatureSymbol)."
    }

    private func precipitationSummary(
        samples: [PrecipitationChartPoint],
        totalCount: Int
    ) -> String {
        let peak = Int((samples.map(\.percent).max() ?? 0).rounded())
        let missing = totalCount - samples.count
        if missing > 0 {
            return "Precipitation chance over the next \(horizon.hourCount) hours, " +
                "peaking at \(peak) percent, with \(missing) hours unavailable."
        }
        return "Precipitation chance over the next \(horizon.hourCount) hours, peaking at \(peak) percent."
    }

    private func windSummary(points: [WindChartPoint], totalCount: Int) -> String {
        let speeds = points.map(\.speed)
        let minSpeed = Int((speeds.min() ?? 0).rounded())
        let maxSpeed = Int((speeds.max() ?? 0).rounded())
        let missing = totalCount - points.count
        let rangeText = minSpeed == maxSpeed
            ? "\(maxSpeed) \(unitSystem.windUnit)"
            : "\(minSpeed) to \(maxSpeed) \(unitSystem.windUnit)"
        if missing > 0 {
            return "Wind speed over the next \(horizon.hourCount) hours, \(rangeText), with \(missing) hours unavailable."
        }
        return "Wind speed over the next \(horizon.hourCount) hours, \(rangeText)."
    }
}

private struct PrecipitationChartPoint: Identifiable {
    let id: UUID
    let date: Date
    let percent: Double
}

private struct WindChartPoint: Identifiable {
    let id: UUID
    let date: Date
    let speed: Double
    let segmentID: Int
    let isIsolated: Bool
}

struct HourlyDetailRows: View {
    let items: [HourlyForecastItem]
    let unitSystem: WeatherUnitSystem
    var solar: SolarWeather?
    var onSelect: ((HourlyForecastItem) -> Void)?

    var body: some View {
        let daylightWindow = WeatherDaylight.Window(solar: solar)

        LazyVStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let isDaytime = daylightWindow.isDaytime(item.date)

                Group {
                    if let onSelect {
                        Button {
                            onSelect(item)
                        } label: {
                            HourlyDetailRow(
                                item: item,
                                isDaytime: isDaytime,
                                unitSystem: unitSystem,
                                showsChevron: true
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens hour details")
                    } else {
                        HourlyDetailRow(
                            item: item,
                            isDaytime: isDaytime,
                            unitSystem: unitSystem,
                            showsChevron: false
                        )
                    }
                }

                if index < items.count - 1 {
                    Divider()
                        .overlay(WeatherTheme.divider)
                }
            }
        }
    }
}

private struct HourlyDetailRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .headline) private var tempWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .caption) private var precipWidth: CGFloat = 34
    @ScaledMetric(relativeTo: .caption) private var usWindWidth: CGFloat = 46
    @ScaledMetric(relativeTo: .caption) private var metricWindWidth: CGFloat = 58

    let item: HourlyForecastItem
    let isDaytime: Bool
    let unitSystem: WeatherUnitSystem
    let showsChevron: Bool

    private var timeText: String {
        WeatherFormatters.hourLabel(item.date)
    }

    private var conditionName: String {
        item.condition.displayName(isDaytime: isDaytime)
    }

    private var tempText: String {
        WeatherFormatters.temperature(item.temperature, unitSystem: unitSystem)
    }

    private var windDisplayText: String {
        WeatherFormatters.wind(
            speed: item.windSpeed,
            direction: nil,
            unitSystem: unitSystem
        )
    }

    private var accessibilitySummary: String {
        let precipText = item.precipitationChance.map(WeatherFormatters.percent) ?? "unavailable"
        let windText = item.windSpeed != nil ? windDisplayText : "unavailable"
        return "\(timeText), \(conditionName), \(tempText), " +
            "precipitation chance \(precipText), wind \(windText)"
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedLayout
            } else {
                standardLayout
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var standardLayout: some View {
        HStack(spacing: 8) {
            Text(timeText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(WeatherTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: timeWidth, alignment: .leading)

            ConditionIcon(
                condition: item.condition,
                isDaytime: isDaytime,
                size: 20,
                precipitationChance: item.precipitationChance
            )
            .frame(width: 28)

            Text(tempText)
                .font(.headline.monospacedDigit())
                .foregroundStyle(WeatherTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: tempWidth, alignment: .leading)

            if dynamicTypeSize < .xLarge {
                Text(conditionName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(WeatherTheme.secondaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 4)
            }

            PrecipitationChanceLabel(chance: item.precipitationChance, showsIcon: false)
                .font(.caption.weight(.medium))
                .foregroundStyle(WeatherTheme.accent)
                .lineLimit(1)
                .frame(minWidth: precipWidth, alignment: .trailing)

            Text(windDisplayText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(WeatherTheme.secondaryText)
                .lineLimit(1)
                .frame(
                    minWidth: unitSystem == .us ? usWindWidth : metricWindWidth,
                    alignment: .trailing
                )

            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(WeatherTheme.tertiaryText)
                    .accessibilityHidden(true)
            }
        }
    }

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(timeText)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(WeatherTheme.primaryText)

                Spacer(minLength: 8)

                ConditionIcon(
                    condition: item.condition,
                    isDaytime: isDaytime,
                    size: 26,
                    precipitationChance: item.precipitationChance
                )

                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(WeatherTheme.tertiaryText)
                        .accessibilityHidden(true)
                }
            }

            Text(conditionName)
                .font(.subheadline)
                .foregroundStyle(WeatherTheme.secondaryText)

            Text(tempText)
                .font(.headline.monospacedDigit())
                .foregroundStyle(WeatherTheme.primaryText)

            HStack(spacing: 16) {
                PrecipitationChanceLabel(chance: item.precipitationChance, showsIcon: true)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(WeatherTheme.accent)

                HStack(spacing: 4) {
                    Image(systemName: "wind")
                        .font(.caption)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .accessibilityHidden(true)
                    Text(windDisplayText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(WeatherTheme.secondaryText)
                }
            }
        }
    }
}

private enum HourlyMetric: String, CaseIterable, Identifiable {
    case temperature
    case precipitation
    case wind

    var id: Self { self }

    var title: String {
        switch self {
        case .temperature: "Temp"
        case .precipitation: "Rain"
        case .wind: "Wind"
        }
    }
}

private enum HourlyHorizon: String, CaseIterable, Identifiable {
    case twentyFour
    case fortyEight

    var id: Self { self }
    var hourCount: Int { self == .twentyFour ? 24 : 48 }
    var title: String { self == .twentyFour ? "24h" : "48h" }
    var xAxisStrideHours: Int { self == .twentyFour ? 6 : 12 }
}

private extension View {
    func weatherChartFrame() -> some View {
        frame(height: 220)
    }

    func weatherChartXAxis(horizon: HourlyHorizon) -> some View {
        chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: horizon.xAxisStrideHours)) { _ in
                AxisGridLine()
                    .foregroundStyle(WeatherTheme.divider)
                AxisValueLabel(format: .dateTime.hour())
                    .foregroundStyle(WeatherTheme.tertiaryText)
            }
        }
    }

    @ViewBuilder
    func optionalChartXScale(domain: ClosedRange<Date>?) -> some View {
        if let domain {
            chartXScale(domain: domain)
        } else {
            self
        }
    }
}
