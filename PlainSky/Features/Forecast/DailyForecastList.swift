import SwiftUI

struct DailyForecastList: View {
    let items: [DailyForecastItem]
    /// Height the list should grow to fill. Rows stretch evenly to reach it but
    /// never shrink below their natural height.
    var minimumHeight: CGFloat = 0

    private var minimumRowHeight: CGFloat {
        guard !items.isEmpty else { return 0 }
        let dividers = CGFloat(items.count - 1)
        return max(0, (minimumHeight - dividers) / CGFloat(items.count))
    }

    var body: some View {
        WeatherCard(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    NavigationLink {
                        DayForecastDetailView(day: item)
                    } label: {
                        DailyForecastRow(item: item)
                            .frame(minHeight: minimumRowHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < items.count - 1 {
                        Divider()
                            .overlay(WeatherTheme.divider)
                            .padding(.horizontal, 16)
                    }
                }
            }
        }
    }
}

private struct DailyForecastRow: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .subheadline) private var dayWidth: CGFloat = 52
    @ScaledMetric(relativeTo: .subheadline) private var tempColumnWidth: CGFloat = 32
    @ScaledMetric(relativeTo: .caption) private var precipColumnWidth: CGFloat = 40

    let item: DailyForecastItem

    private var hasDaytime: Bool {
        item.daytimeHigh != nil
    }

    private var conditionName: String {
        item.daytimeCondition.displayName(isDaytime: hasDaytime)
    }

    private var high: String {
        WeatherFormatters.temperature(item.daytimeHigh, unitSystem: store.unitSystem)
    }

    private var low: String {
        WeatherFormatters.temperature(item.overnightLow, unitSystem: store.unitSystem)
    }

    private var daytimeChance: Double? {
        hasDaytime ? item.daytimePrecipitationChance : nil
    }

    private var accessibilitySummary: String {
        let dayTitle = WeatherFormatters.fullForecastDay(item.date, hasDaytimePeriod: hasDaytime)
        let dateTitle = WeatherFormatters.monthDay(item.date)
        let lowLabel = item.overnightLow != nil ? low : "unavailable"
        let nightPrecipLabel = item.nighttimePrecipitationChance.map(WeatherFormatters.percent)
            ?? "unavailable"

        if hasDaytime {
            let dayPrecipLabel = item.daytimePrecipitationChance.map(WeatherFormatters.percent)
                ?? "unavailable"
            return "\(dayTitle), \(dateTitle). \(conditionName). " +
                "High \(high), low \(lowLabel). " +
                "Day precipitation \(dayPrecipLabel), night precipitation \(nightPrecipLabel)."
        }

        return "\(dayTitle), \(dateTitle). \(conditionName). " +
            "Low \(lowLabel). " +
            "Night precipitation \(nightPrecipLabel)."
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedLayout
            } else {
                standardLayout
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityHint("Opens day details")
    }

    private var standardLayout: some View {
        HStack(spacing: 8) {
            dayLabel
                .frame(width: dayWidth, alignment: .leading)

            ConditionIcon(condition: item.daytimeCondition, isDaytime: hasDaytime, size: 25)
                .frame(width: 28)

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

            HStack(spacing: 6) {
                temperatureColumn(value: high, label: "H", color: WeatherTheme.primaryText)
                temperatureColumn(value: low, label: "L", color: WeatherTheme.secondaryText)
            }

            HStack(spacing: 6) {
                precipitationColumn(chance: daytimeChance, label: "Day")

                Rectangle()
                    .fill(WeatherTheme.divider)
                    .frame(width: 1, height: 26)

                precipitationColumn(chance: item.nighttimePrecipitationChance, label: "Night")
            }
            .padding(.leading, 4)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(WeatherTheme.tertiaryText)
                .accessibilityHidden(true)
        }
    }

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                dayLabel
                Spacer(minLength: 8)
                ConditionIcon(condition: item.daytimeCondition, isDaytime: hasDaytime, size: 30)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WeatherTheme.tertiaryText)
                    .accessibilityHidden(true)
            }

            Text(conditionName)
                .font(.subheadline)
                .foregroundStyle(WeatherTheme.secondaryText)

            Text(hasDaytime ? "H \(high)  L \(low)" : "L \(low)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(WeatherTheme.primaryText)

            HStack(alignment: .top, spacing: 16) {
                if hasDaytime {
                    precipitationColumn(chance: daytimeChance, label: "Day")
                }
                precipitationColumn(chance: item.nighttimePrecipitationChance, label: "Night")
            }
        }
    }

    private var dayLabel: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(WeatherFormatters.compactDay(item.date, hasDaytimePeriod: hasDaytime))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(WeatherTheme.primaryText)

            Text(WeatherFormatters.monthDay(item.date))
                .font(.caption2)
                .foregroundStyle(WeatherTheme.secondaryText)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private func temperatureColumn(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)

            Text(label)
                .font(.caption2)
                .foregroundStyle(WeatherTheme.tertiaryText)
        }
        .frame(minWidth: tempColumnWidth)
    }

    private func precipitationColumn(chance: Double?, label: String) -> some View {
        VStack(spacing: 2) {
            PrecipitationChanceLabel(chance: chance)
                .font(.caption.weight(.semibold))
                .foregroundStyle(WeatherTheme.accent)

            Text(label)
                .font(.caption2)
                .foregroundStyle(WeatherTheme.tertiaryText)
        }
        .frame(minWidth: precipColumnWidth)
        .lineLimit(1)
    }
}
