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
                            .padding(.horizontal, 14)
                    }
                }
            }
        }
    }
}

private struct DailyForecastRow: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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

    private var dayChance: String {
        WeatherFormatters.percent(hasDaytime ? item.daytimePrecipitationChance : nil)
    }

    private var nightChance: String {
        WeatherFormatters.percent(item.nighttimePrecipitationChance)
    }

    private var daytimeChance: Double? {
        hasDaytime ? item.daytimePrecipitationChance : nil
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedLayout
            } else {
                standardLayout
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(WeatherFormatters.fullForecastDay(item.date, hasDaytimePeriod: hasDaytime)), " +
            "\(WeatherFormatters.monthDay(item.date)). \(conditionName). " +
            "High \(high), low \(low). " +
            "Day precipitation \(dayChance), night precipitation \(nightChance)."
        )
        .accessibilityHint("Opens day details")
    }

    private var standardLayout: some View {
        HStack(spacing: 6) {
            dayLabel
                .frame(width: 48, alignment: .leading)

            ConditionIcon(condition: item.daytimeCondition, isDaytime: hasDaytime, size: 26)
                .frame(width: 30)

            if dynamicTypeSize < .xLarge {
                Text(conditionName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(WeatherTheme.secondaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }

            temperatureColumn(value: high, label: "H", color: WeatherTheme.primaryText)
            temperatureColumn(value: low, label: "L", color: WeatherTheme.secondaryText)

            precipitationColumn(chance: daytimeChance, label: "Day")
                .padding(.leading, 2)

            Rectangle()
                .fill(WeatherTheme.divider)
                .frame(width: 1, height: 30)

            precipitationColumn(chance: item.nighttimePrecipitationChance, label: "Night")

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(WeatherTheme.tertiaryText)
        }
    }

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                dayLabel
                Spacer()
                ConditionIcon(condition: item.daytimeCondition, isDaytime: hasDaytime, size: 30)
            }

            Text(conditionName)
                .font(.subheadline)
                .foregroundStyle(WeatherTheme.secondaryText)

            Text("H \(high)  L \(low)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(WeatherTheme.primaryText)

            HStack(alignment: .top, spacing: 16) {
                precipitationColumn(chance: daytimeChance, label: "Day")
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
        VStack(spacing: 1) {
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)

            Text(label)
                .font(.caption2)
                .foregroundStyle(WeatherTheme.tertiaryText)
        }
        .frame(minWidth: 30)
    }

    private func precipitationColumn(chance: Double?, label: String) -> some View {
        VStack(spacing: 1) {
            PrecipitationChanceLabel(chance: chance)
                .font(.caption.weight(.semibold))
                .foregroundStyle(WeatherTheme.accent)

            Text(label)
                .font(.caption2)
                .foregroundStyle(WeatherTheme.tertiaryText)
        }
        .frame(minWidth: 38)
        .lineLimit(1)
    }
}
