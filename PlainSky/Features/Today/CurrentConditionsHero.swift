import SwiftUI

struct CurrentConditionsHero: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var temperatureSize: CGFloat = 96

    let current: WeatherProductState<CurrentConditions>
    let today: DailyForecastItem?

    private var highLowText: String? {
        guard let today else { return nil }

        var parts: [String] = []
        if today.daytimeHigh != nil {
            parts.append("H: \(temperature(today.daytimeHigh))")
        }
        if today.overnightLow != nil {
            parts.append("L: \(temperature(today.overnightLow))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "  ")
    }

    private var accessibilitySummary: String {
        var parts: [String] = []

        if let currentValue = current.value {
            parts.append("Current temperature \(temperature(currentValue.temperature))")
            parts.append(currentValue.conditionDescription)
            if let apparentTemperature = currentValue.apparentTemperature {
                parts.append("Feels like \(temperature(apparentTemperature))")
            }
        } else {
            parts.append(currentStatus)
        }

        if let today {
            if today.daytimeHigh != nil {
                parts.append("High \(temperature(today.daytimeHigh))")
            }
            if today.overnightLow != nil {
                parts.append("Low \(temperature(today.overnightLow))")
            }
        }

        return parts.joined(separator: ", ")
    }

    var body: some View {
        let currentValue = current.value

        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(WeatherFormatters.temperature(
                    currentValue?.temperature,
                    unitSystem: store.unitSystem
                ))
                    .font(.system(size: temperatureSize, weight: .medium))
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)

                Text(currentValue?.conditionDescription ?? currentStatus)
                    .font(.title2.weight(.semibold))

                VStack(alignment: .leading, spacing: 2) {
                    if let apparentTemperature = currentValue?.apparentTemperature {
                        Text("Feels like \(temperature(apparentTemperature))")
                    }

                    if let highLowText {
                        Text(highLowText)
                    }
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(WeatherTheme.heroText)
                .padding(.top, 2)
            }
            .foregroundStyle(WeatherTheme.heroText)
            .heroTextShadow()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)

            if !current.isLoading,
               currentValue == nil,
               let message = current.message,
               message != store.lastRefreshError {
                WeatherUnavailableCard(
                    title: "Current conditions unavailable",
                    message: message,
                    icon: "thermometer.medium.slash"
                )
            }
        }
    }

    private var currentStatus: String {
        current.isLoading ? "Checking current conditions" : "Current conditions unavailable"
    }

    private func temperature(_ value: Double?) -> String {
        WeatherFormatters.temperature(value, unitSystem: store.unitSystem)
    }
}
