import SwiftUI

struct WeatherMetricDetailSheet: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .title) private var heroValueSize: CGFloat = 32

    let metric: WeatherMetric
    let current: WeatherProductState<CurrentConditions>
    let uvIndex: WeatherProductState<Int>
    let solar: WeatherProductState<SolarWeather>

    var body: some View {
        NavigationStack {
            ZStack {
                WeatherBackdrop(style: .calm)

                ScrollView {
                    VStack(spacing: 16) {
                        hero

                        if isProductLoading {
                            WeatherLoadingCard(title: "Loading \(title.lowercased())")
                        } else if let unavailableMessage {
                            WeatherUnavailableCard(
                                title: "\(title) unavailable",
                                message: unavailableMessage,
                                icon: icon
                            )
                        } else {
                            detailCard
                        }

                        if let source = attributionSource {
                            WeatherCard {
                                WeatherProviderAttributionView(metadata: source)
                            }
                        }
                    }
                    .padding(WeatherTheme.horizontalPadding)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(title)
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

    private var isProductLoading: Bool {
        switch metric {
        case .uv:
            uvIndex.isLoading
        case .sun:
            solar.isLoading
        case .wind, .humidity, .visibility, .pressure:
            current.isLoading
        }
    }

    private var unavailableMessage: String? {
        switch metric {
        case .uv:
            uvIndex.message
        case .sun:
            solar.message
        case .wind, .humidity, .visibility, .pressure:
            current.message
        }
    }

    private var attributionSource: WeatherSourceMetadata? {
        let source: WeatherSourceMetadata?
        switch metric {
        case .uv:
            source = uvIndex.validation?.source ?? solar.validation?.source ?? solar.value?.source
        case .sun:
            source = solar.validation?.source ?? solar.value?.source
        default:
            source = current.validation?.source ?? current.value?.source
        }
        return source?.provider == .weatherKit && source?.attributionLegalURL != nil
            ? source
            : nil
    }

    private var hero: some View {
        WeatherCard {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(WeatherTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(WeatherTheme.accent.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(primaryValue)
                        .font(.system(size: heroValueSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(WeatherTheme.primaryText)
                        .minimumScaleFactor(0.75)

                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(WeatherTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var detailCard: some View {
        WeatherCard {
            VStack(spacing: 0) {
                SectionHeader(title: "Details")
                    .padding(.bottom, 8)

                ForEach(Array(detailRows.enumerated()), id: \.offset) { index, row in
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.label)
                            .font(.subheadline)
                            .foregroundStyle(WeatherTheme.secondaryText)

                        Spacer()

                        Text(row.value)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(WeatherTheme.primaryText)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)

                    if index < detailRows.count - 1 {
                        Divider()
                            .overlay(WeatherTheme.divider)
                    }
                }
            }
        }
    }

    private var title: String {
        switch metric {
        case .wind: "Wind"
        case .humidity: "Humidity"
        case .uv: "UV Index"
        case .sun: "Sunrise & Sunset"
        case .visibility: "Visibility"
        case .pressure: "Pressure"
        }
    }

    private var icon: String {
        switch metric {
        case .wind: "wind"
        case .humidity: "humidity.fill"
        case .uv: "sun.max.fill"
        case .sun: "sunset.fill"
        case .visibility: "eye.fill"
        case .pressure: "gauge.with.dots.needle.33percent"
        }
    }

    private var primaryValue: String {
        let currentValue = current.value
        let solarValue = solar.value

        switch metric {
        case .wind:
            return WeatherFormatters.wind(
                speed: currentValue?.windSpeed,
                direction: currentValue?.windDirection,
                unitSystem: store.unitSystem
            )
        case .humidity:
            return WeatherFormatters.percent(currentValue?.humidity)
        case .uv:
            return uvIndex.value.map(String.init) ?? "—"
        case .sun:
            return solarValue?.sunset.map(WeatherFormatters.hour) ?? "—"
        case .visibility:
            return WeatherFormatters.visibility(
                currentValue?.visibilityMiles,
                unitSystem: store.unitSystem
            )
        case .pressure:
            return WeatherFormatters.pressure(
                currentValue?.pressureMillibars,
                unitSystem: store.unitSystem
            )
        }
    }

    private var summary: String {
        if isProductLoading {
            return "Checking \(title.lowercased())…"
        }
        if unavailableMessage != nil {
            return "\(title) is currently unavailable"
        }

        switch metric {
        case .wind:
            return "Current station wind"
        case .humidity:
            return "Current relative humidity"
        case .uv:
            if let uvValue = uvIndex.value {
                return "\(WeatherFormatters.uvCategory(uvValue)) · Current available UV index"
            }
            return "Current available UV index"
        case .sun:
            return "Today's solar events"
        case .visibility:
            return "Current observed visibility"
        case .pressure:
            return "Current station pressure"
        }
    }

    private var detailRows: [(label: String, value: String)] {
        let currentValue = current.value
        let solarValue = solar.value

        switch metric {
        case .wind:
            return [
                ("Direction", currentValue?.windDirection ?? "—"),
                (
                    "Speed",
                    WeatherFormatters.wind(
                        speed: currentValue?.windSpeed,
                        direction: nil,
                        unitSystem: store.unitSystem
                    )
                ),
                (
                    "Gusts",
                    WeatherFormatters.wind(
                        speed: currentValue?.windGust,
                        direction: nil,
                        unitSystem: store.unitSystem
                    )
                )
            ]

        case .humidity:
            return [
                ("Relative humidity", WeatherFormatters.percent(currentValue?.humidity)),
                (
                    "Dew point",
                    WeatherFormatters.temperature(
                        currentValue?.dewPoint,
                        unitSystem: store.unitSystem
                    )
                )
            ]

        case .uv:
            return [
                ("UV index", uvIndex.value.map(String.init) ?? "—"),
                ("Category", uvIndex.value.map(WeatherFormatters.uvCategory) ?? "—")
            ]

        case .sun:
            return [
                ("Sunrise", solarValue?.sunrise.map(WeatherFormatters.hour) ?? "—"),
                ("Sunset", solarValue?.sunset.map(WeatherFormatters.hour) ?? "—")
            ]

        case .visibility:
            return [
                (
                    "Visibility",
                    WeatherFormatters.visibility(
                        currentValue?.visibilityMiles,
                        unitSystem: store.unitSystem
                    )
                )
            ]

        case .pressure:
            return [
                (
                    "Pressure",
                    WeatherFormatters.pressure(
                        currentValue?.pressureMillibars,
                        unitSystem: store.unitSystem
                    )
                )
            ]
        }
    }
}
