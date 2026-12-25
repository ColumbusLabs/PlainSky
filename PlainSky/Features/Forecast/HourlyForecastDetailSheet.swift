import SwiftUI

struct HourlyForecastDetailSheet: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .largeTitle) private var heroTempSize: CGFloat = 36

    let item: HourlyForecastItem

    private var isDaytime: Bool {
        WeatherDaylight.isDaytime(item.date, solar: store.solarEvents.value)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                WeatherBackdrop(style: .calm)

                ScrollView {
                    VStack(spacing: 16) {
                        hero

                        WeatherCard {
                            VStack(alignment: .leading, spacing: 0) {
                                SectionHeader(title: "Details")
                                    .padding(.bottom, 8)

                                detailRow(
                                    "Feels like",
                                    WeatherFormatters.temperature(
                                        item.apparentTemperature,
                                        unitSystem: store.unitSystem
                                    )
                                )
                                divider
                                detailRow(
                                    "Precipitation",
                                    WeatherFormatters.percent(item.precipitationChance)
                                )
                                divider
                                detailRow(
                                    "Humidity",
                                    WeatherFormatters.percent(item.humidity)
                                )
                                divider
                                detailRow(
                                    "Dew point",
                                    WeatherFormatters.temperature(
                                        item.dewPoint,
                                        unitSystem: store.unitSystem
                                    )
                                )
                                divider
                                detailRow(
                                    "Wind",
                                    WeatherFormatters.wind(
                                        speed: item.windSpeed,
                                        direction: nil,
                                        unitSystem: store.unitSystem
                                    )
                                )
                                divider
                                detailRow(
                                    "Gusts",
                                    WeatherFormatters.wind(
                                        speed: item.windGust,
                                        direction: nil,
                                        unitSystem: store.unitSystem
                                    )
                                )
                                divider
                                SourceFreshnessView(metadata: item.source)
                                    .padding(.top, 12)
                            }
                        }
                    }
                    .padding(WeatherTheme.horizontalPadding)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(item.date.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private var hero: some View {
        let conditionName = item.condition.displayName(isDaytime: isDaytime)

        return WeatherCard {
            HStack(spacing: 16) {
                ConditionIcon(
                    condition: item.condition,
                    isDaytime: isDaytime,
                    size: 38,
                    precipitationChance: item.precipitationChance
                )
                .frame(width: 56)

                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        WeatherFormatters.temperature(
                            item.temperature,
                            unitSystem: store.unitSystem
                        )
                    )
                    .font(.system(size: heroTempSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(WeatherTheme.primaryText)

                    Text(conditionName)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(WeatherTheme.secondaryText)
                }

                Spacer()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var divider: some View {
        Divider()
            .overlay(WeatherTheme.divider)
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(WeatherTheme.secondaryText)

                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WeatherTheme.primaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(WeatherTheme.secondaryText)

                    Spacer()

                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WeatherTheme.primaryText)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value == "—" ? "unavailable" : value)")
    }
}
