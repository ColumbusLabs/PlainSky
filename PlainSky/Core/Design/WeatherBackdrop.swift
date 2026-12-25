import SwiftUI

enum WeatherBackdropStyle {
    case clear
    case cloudy
    case rain
    case rainNight
    case heavyRain
    case heavyRainNight
    case thunderstorm
    case thunderstormNight
    case snow
    case snowNight
    case night
    /// Soft sky gradient for settings-style screens where text sits directly on the backdrop.
    case calm

    static func forConditions(
        _ condition: WeatherCondition,
        isDaytime: Bool
    ) -> WeatherBackdropStyle {
        switch condition {
        case .rain:
            return isDaytime ? .rain : .rainNight
        case .heavyRain:
            return isDaytime ? .heavyRain : .heavyRainNight
        case .thunderstorm:
            return isDaytime ? .thunderstorm : .thunderstormNight
        case .snow:
            return isDaytime ? .snow : .snowNight
        case .cloudy, .fog:
            return isDaytime ? .cloudy : .night
        case .clear, .mostlyClear, .partlyCloudy, .windy, .unknown:
            return isDaytime ? .clear : .night
        }
    }

    static func current(
        for snapshot: WeatherSnapshot,
        at date: Date = Date()
    ) -> WeatherBackdropStyle {
        forConditions(
            snapshot.current.condition,
            isDaytime: WeatherDaylight.isDaytime(date, solar: snapshot.solar)
        )
    }

    static func current(
        for state: WeatherScreenState,
        at date: Date = Date()
    ) -> WeatherBackdropStyle {
        guard let current = state.current.value else { return .calm }
        return forConditions(
            current.condition,
            isDaytime: WeatherDaylight.isDaytime(date, solar: state.solarEvents.value)
        )
    }

    @MainActor
    static func current(
        for store: WeatherStore,
        at date: Date = Date()
    ) -> WeatherBackdropStyle {
        guard let current = store.current.value else { return .calm }
        return forConditions(
            current.condition,
            isDaytime: WeatherDaylight.isDaytime(date, solar: store.solarEvents.value)
        )
    }

    var imageName: String? {
        switch self {
        case .clear, .cloudy: "SkyDay"
        case .night: "SkyNight"
        case .rain: "SkyRainDay"
        case .rainNight: "SkyRainNight"
        case .heavyRain: "SkyHeavyRainDay"
        case .heavyRainNight: "SkyHeavyRainNight"
        case .thunderstorm: "SkyThunderstormDay"
        case .thunderstormNight: "SkyThunderstormNight"
        case .snow: "SkySnowDay"
        case .snowNight: "SkySnowNight"
        case .calm: nil
        }
    }

    fileprivate var saturation: Double {
        switch self {
        case .cloudy: 0.35
        default: 1
        }
    }

    fileprivate var tint: Color {
        switch self {
        case .cloudy: Color(red: 0.55, green: 0.62, blue: 0.70).opacity(0.28)
        default: .clear
        }
    }
}

struct WeatherBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    var style: WeatherBackdropStyle = .calm

    var body: some View {
        ZStack {
            calmGradient

            if let imageName = style.imageName {
                skyPhoto(named: imageName)

                // Deepens the sky behind the header so white text stays
                // readable over bright clouds without hiding the photo.
                LinearGradient(
                    stops: [
                        .init(color: WeatherTheme.skyScrim.opacity(0.36), location: 0),
                        .init(color: WeatherTheme.skyScrim.opacity(0.28), location: 0.3),
                        .init(color: WeatherTheme.skyScrim.opacity(0.12), location: 0.45),
                        .init(color: .clear, location: 0.6)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .drawingGroup(opaque: true)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Rich sky-blue top gradient in light mode (>= 4.5:1 behind white hero
    /// text during loading/unavailable states) and deep night sky in dark mode.
    private var calmGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                stops: [
                    .init(color: Color(red: 0.04, green: 0.09, blue: 0.18), location: 0),
                    .init(color: Color(red: 0.07, green: 0.14, blue: 0.26), location: 0.48),
                    .init(color: Color(red: 0.11, green: 0.19, blue: 0.33), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }

        return LinearGradient(
            stops: [
                .init(color: Color(red: 0.16, green: 0.42, blue: 0.72), location: 0),
                .init(color: Color(red: 0.21, green: 0.46, blue: 0.75), location: 0.35),
                .init(color: Color(red: 0.62, green: 0.79, blue: 0.94), location: 0.72),
                .init(color: Color(red: 0.85, green: 0.93, blue: 0.99), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    @ViewBuilder
    private func skyPhoto(named imageName: String) -> some View {
        let base = Color.clear
            .overlay(alignment: .top) {
                Image(imageName)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()

        if style == .cloudy {
            base
                .saturation(style.saturation)
                .overlay(style.tint)
        } else if style.saturation != 1 {
            base
                .saturation(style.saturation)
        } else {
            base
        }
    }
}
