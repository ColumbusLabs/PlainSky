import Foundation

enum WeatherDaylight {
    static let fallbackSunriseMinute = 6 * 60 + 30
    static let fallbackSunsetMinute = 19 * 60 + 30

    /// Precomputed sunrise and sunset bounds for repeated daytime checks
    /// across an hourly strip or list without re-extracting solar components.
    struct Window: Equatable, Sendable {
        let sunriseMinute: Int
        let sunsetMinute: Int
        let calendar: Calendar

        init(
            solar: SolarWeather?,
            calendar: Calendar = .autoupdatingCurrent
        ) {
            self.calendar = calendar
            sunriseMinute = solar?.sunrise.map {
                WeatherDaylight.minuteOfDay($0, calendar: calendar)
            } ?? WeatherDaylight.fallbackSunriseMinute
            sunsetMinute = solar?.sunset.map {
                WeatherDaylight.minuteOfDay($0, calendar: calendar)
            } ?? WeatherDaylight.fallbackSunsetMinute
        }

        func isDaytime(_ date: Date) -> Bool {
            let minute = WeatherDaylight.minuteOfDay(date, calendar: calendar)
            return minute >= sunriseMinute && minute < sunsetMinute
        }
    }

    /// Compares time of day only, so today's sunrise and sunset also approximate nearby days.
    static func isDaytime(
        _ date: Date,
        solar: SolarWeather?,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Bool {
        Window(solar: solar, calendar: calendar).isDaytime(date)
    }

    fileprivate static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }
}
