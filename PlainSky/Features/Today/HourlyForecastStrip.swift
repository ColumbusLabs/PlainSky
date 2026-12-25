import SwiftUI

struct HourlyForecastStrip: View {
    @Environment(WeatherStore.self) private var store
    @ScaledMetric(relativeTo: .body) private var cellWidth: CGFloat = 58

    let items: [HourlyForecastItem]
    var onSeeAll: (() -> Void)?

    @State private var selectedItem: HourlyForecastItem?

    var body: some View {
        let daylight = WeatherDaylight.Window(solar: store.solarEvents.value)

        WeatherCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                header

                Divider()
                    .overlay(WeatherTheme.divider)
                    .padding(.horizontal, WeatherTheme.cardPadding)

                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            cell(
                                item: item,
                                label: index == 0 ? "Now" : WeatherFormatters.hourLabel(item.date),
                                isDaytime: daylight.isDaytime(item.date),
                                showsTrailingDivider: index < items.count - 1
                            )
                        }
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 20)
                }
                .scrollIndicators(.hidden)
                .mask {
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(.black)
                        LinearGradient(
                            colors: [.black, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: 24)
                    }
                }
            }
        }
        .sheet(item: $selectedItem) { item in
            HourlyForecastDetailSheet(item: item)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private var header: some View {
        if let onSeeAll {
            Button(action: onSeeAll) {
                SectionHeader(title: "Hourly Forecast", showsChevron: true)
                    .padding(.horizontal, WeatherTheme.cardPadding)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the hourly forecast")
        } else {
            SectionHeader(title: "Hourly Forecast")
                .padding(.horizontal, WeatherTheme.cardPadding)
                .padding(.vertical, 12)
        }
    }

    private func cell(
        item: HourlyForecastItem,
        label: String,
        isDaytime: Bool,
        showsTrailingDivider: Bool
    ) -> some View {
        let temperature = WeatherFormatters.temperature(item.temperature, unitSystem: store.unitSystem)
        let precipitation = item.precipitationChance.map { WeatherFormatters.percent($0) } ?? "unavailable"

        return Button {
            selectedItem = item
        } label: {
            VStack(spacing: 8) {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WeatherTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                ConditionIcon(
                    condition: item.condition,
                    isDaytime: isDaytime,
                    size: 22,
                    precipitationChance: item.precipitationChance
                )
                .frame(height: 26)

                Text(temperature)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(WeatherTheme.primaryText)

                PrecipitationChanceLabel(chance: item.precipitationChance, showsIcon: false)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(WeatherTheme.accent)
            }
            .frame(minWidth: max(58, cellWidth))
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .overlay(alignment: .trailing) {
                if showsTrailingDivider {
                    Rectangle()
                        .fill(WeatherTheme.divider)
                        .frame(width: 1)
                        .padding(.vertical, 12)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(item.condition.displayName(isDaytime: isDaytime)), \(temperature), precipitation chance \(precipitation)")
        .accessibilityHint("Opens hour details")
    }
}
