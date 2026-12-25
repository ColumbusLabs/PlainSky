import SwiftUI

struct DailyForecastPreview: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let items: [DailyForecastItem]
    var onSeeAll: (() -> Void)?

    var body: some View {
        Button {
            onSeeAll?()
        } label: {
            WeatherCard {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(
                        title: "Next \(items.count) Days",
                        showsChevron: onSeeAll != nil
                    )

                    if dynamicTypeSize >= .xxLarge {
                        VStack(spacing: 12) {
                            ForEach(items) { item in
                                row(item)
                            }
                        }
                    } else {
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(items) { item in
                                column(item)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(onSeeAll == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityHint("Opens the daily forecast")
    }

    private var accessibilitySummary: String {
        let daySummaries = items.map { item -> String in
            let hasDaytime = item.daytimeHigh != nil
            let dayName = WeatherFormatters.fullForecastDay(item.date, hasDaytimePeriod: hasDaytime)
            let condition = item.daytimeCondition.displayName(isDaytime: hasDaytime)
            var parts = [dayName, condition]

            if let high = item.daytimeHigh {
                parts.append("high \(WeatherFormatters.temperature(high, unitSystem: store.unitSystem))")
            }
            if let low = item.overnightLow {
                parts.append("low \(WeatherFormatters.temperature(low, unitSystem: store.unitSystem))")
            }
            if let precip = chance(item) {
                parts.append("\(WeatherFormatters.percent(precip)) precipitation")
            }

            return parts.joined(separator: ", ")
        }

        return "Next \(items.count) days. " + daySummaries.joined(separator: ". ")
    }

    private func column(_ item: DailyForecastItem) -> some View {
        let hasDaytime = item.daytimeHigh != nil

        return VStack(spacing: 8) {
            Text(WeatherFormatters.compactDay(item.date, hasDaytimePeriod: hasDaytime))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(WeatherTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            ConditionIcon(
                condition: item.daytimeCondition,
                isDaytime: hasDaytime,
                size: 24,
                precipitationChance: chance(item)
            )
            .frame(height: 28)

            stackedTemperatures(item)
                .font(.subheadline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            precipitation(item)
        }
    }

    private func row(_ item: DailyForecastItem) -> some View {
        let hasDaytime = item.daytimeHigh != nil

        return HStack(spacing: 12) {
            Text(WeatherFormatters.compactDay(item.date, hasDaytimePeriod: hasDaytime))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(WeatherTheme.primaryText)

            ConditionIcon(
                condition: item.daytimeCondition,
                isDaytime: hasDaytime,
                size: 24,
                precipitationChance: chance(item)
            )

            Spacer(minLength: 8)

            precipitation(item)

            inlineTemperatures(item)
                .font(.subheadline.monospacedDigit())
        }
    }

    private func stackedTemperatures(_ item: DailyForecastItem) -> some View {
        VStack(spacing: 2) {
            if item.daytimeHigh != nil {
                temperaturePair(
                    label: "H",
                    value: WeatherFormatters.temperature(item.daytimeHigh, unitSystem: store.unitSystem),
                    isPrimary: true
                )
            }

            temperaturePair(
                label: "L",
                value: WeatherFormatters.temperature(item.overnightLow, unitSystem: store.unitSystem),
                isPrimary: false
            )
        }
    }

    private func inlineTemperatures(_ item: DailyForecastItem) -> some View {
        HStack(spacing: 8) {
            if item.daytimeHigh != nil {
                temperaturePair(
                    label: "H",
                    value: WeatherFormatters.temperature(item.daytimeHigh, unitSystem: store.unitSystem),
                    isPrimary: true
                )
            }

            temperaturePair(
                label: "L",
                value: WeatherFormatters.temperature(item.overnightLow, unitSystem: store.unitSystem),
                isPrimary: false
            )
        }
    }

    private func temperaturePair(label: String, value: String, isPrimary: Bool) -> some View {
        HStack(spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(WeatherTheme.tertiaryText)

            Text(value)
                .fontWeight(isPrimary ? .semibold : .regular)
                .foregroundStyle(isPrimary ? WeatherTheme.primaryText : WeatherTheme.secondaryText)
        }
    }

    private func chance(_ item: DailyForecastItem) -> Double? {
        item.daytimeHigh == nil
            ? item.nighttimePrecipitationChance
            : item.daytimePrecipitationChance
    }

    private func precipitation(_ item: DailyForecastItem) -> some View {
        PrecipitationChanceLabel(chance: chance(item), showsIcon: false)
            .font(.caption2.weight(.medium))
            .foregroundStyle(WeatherTheme.accent)
    }
}
