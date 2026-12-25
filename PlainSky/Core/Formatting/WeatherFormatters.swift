import Foundation

enum WeatherFormatters {
    private static let kilometersPerMile = 1.609_344

    private static let hourStyle = Date.FormatStyle(date: .omitted, time: .shortened)
    private static let hourLabelStyle = Date.FormatStyle.dateTime.hour()
    private static let monthDayStyle = Date.FormatStyle.dateTime.month(.abbreviated).day()
    private static let shortWeekdayStyle = Date.FormatStyle.dateTime.weekday(.abbreviated)
    private static let wideWeekdayStyle = Date.FormatStyle.dateTime.weekday(.wide)

    static func temperature(
        _ fahrenheit: Double?,
        unitSystem: WeatherUnitSystem = .us
    ) -> String {
        guard let fahrenheit else { return "—" }
        return "\(Int(temperatureValue(fahrenheit, unitSystem: unitSystem).rounded()))°"
    }

    static func temperatureValue(
        _ fahrenheit: Double,
        unitSystem: WeatherUnitSystem
    ) -> Double {
        switch unitSystem {
        case .us:
            fahrenheit
        case .metric:
            (fahrenheit - 32) * 5 / 9
        }
    }

    static func percent(_ fraction: Double?) -> String {
        guard let fraction else { return "—" }
        return "\(Int((fraction * 100).rounded()))%"
    }

    static func wind(
        speed milesPerHour: Double?,
        direction: String?,
        unitSystem: WeatherUnitSystem = .us
    ) -> String {
        guard let milesPerHour else { return "—" }

        let speed = windSpeedValue(milesPerHour, unitSystem: unitSystem)
        let speedText = "\(Int(speed.rounded())) \(unitSystem.windUnit)"

        guard let direction, !direction.isEmpty else { return speedText }
        return "\(direction) \(speedText)"
    }

    static func windSpeedValue(
        _ milesPerHour: Double,
        unitSystem: WeatherUnitSystem
    ) -> Double {
        switch unitSystem {
        case .us:
            milesPerHour
        case .metric:
            milesPerHour * kilometersPerMile
        }
    }

    static func visibility(
        _ miles: Double?,
        unitSystem: WeatherUnitSystem = .us
    ) -> String {
        guard let miles else { return "—" }

        let value: Double
        switch unitSystem {
        case .us:
            value = miles
        case .metric:
            value = miles * kilometersPerMile
        }

        return "\(Int(value.rounded())) \(unitSystem.visibilityUnit)"
    }

    static func pressure(
        _ millibars: Double?,
        unitSystem: WeatherUnitSystem = .us
    ) -> String {
        guard let millibars else { return "—" }
        return "\(Int(millibars.rounded())) \(unitSystem.pressureUnit)"
    }

    static func hour(_ date: Date) -> String {
        date.formatted(hourStyle)
    }

    /// Hour without minutes, e.g. "11 AM".
    static func hourLabel(_ date: Date) -> String {
        date.formatted(hourLabelStyle)
    }

    static func monthDay(_ date: Date) -> String {
        date.formatted(monthDayStyle)
    }

    /// Short enough for narrow columns: "Today", "Tonight", or an abbreviated weekday.
    static func compactDay(
        _ date: Date,
        hasDaytimePeriod: Bool
    ) -> String {
        if Calendar.autoupdatingCurrent.isDateInToday(date) {
            return hasDaytimePeriod ? "Today" : "Tonight"
        }
        return date.formatted(shortWeekdayStyle)
    }

    static func uvCategory(_ index: Int) -> String {
        switch index {
        case ..<3: "Low"
        case 3..<6: "Moderate"
        case 6..<8: "High"
        case 8..<11: "Very High"
        default: "Extreme"
        }
    }

    static func shortDay(_ date: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(shortWeekdayStyle)
    }

    static func fullDay(_ date: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(wideWeekdayStyle)
    }

    static func shortForecastDay(
        _ date: Date,
        hasDaytimePeriod: Bool
    ) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(date) {
            return hasDaytimePeriod ? "Today" : "Tonight"
        }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(shortWeekdayStyle)
    }

    static func fullForecastDay(
        _ date: Date,
        hasDaytimePeriod: Bool
    ) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(date) {
            return hasDaytimePeriod ? "Today" : "Tonight"
        }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(wideWeekdayStyle)
    }
}
