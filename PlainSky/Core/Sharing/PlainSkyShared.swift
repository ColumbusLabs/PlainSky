import Foundation
import os

/// Identifiers and storage shared by the app, its background refresh task,
/// and the home screen widget.
enum PlainSkyShared {
    static let appGroupID = "group.com.columbuslabs.weatherapp"
    static let backgroundRefreshTaskID = "com.columbuslabs.weatherapp.refresh"
    static let conditionsWidgetKind = "PlainSkyConditionsWidget"

    static let defaults: UserDefaults = UserDefaults(suiteName: appGroupID) ?? .standard
}

/// Which notification types the person wants. Everything except general
/// statements is on by default.
struct WeatherNotificationPreferences: Codable, Hashable, Sendable {
    var warnings = true
    var watches = true
    var advisories = true
    var statements = false
    var precipitationStart = true

    var anyEnabled: Bool {
        warnings || watches || advisories || statements || precipitationStart
    }

    func allows(_ category: WeatherAlertCategory) -> Bool {
        switch category {
        case .warning: warnings
        case .watch: watches
        case .advisory: advisories
        case .statement: statements
        }
    }
}

enum WeatherAlertCategory: String, Codable, Sendable {
    case warning
    case watch
    case advisory
    case statement

    /// NWS event names carry their tier as the final word, e.g.
    /// "Tornado Warning", "Flood Watch", "Heat Advisory".
    init(event: String) {
        let lowered = event.lowercased()
        if lowered.hasSuffix("warning")
            || lowered.contains("emergency")
            || lowered.hasPrefix("evacuation") {
            self = .warning
        } else if lowered.hasSuffix("watch") {
            self = .watch
        } else if lowered.hasSuffix("advisory") {
            self = .advisory
        } else {
            self = .statement
        }
    }
}

/// Compact, already-validated values for the home screen widget.
struct WidgetWeatherSnapshot: Codable, Hashable, Sendable {
    /// Bound persisted hours so App Group UserDefaults stays compact inside
    /// WidgetKit's 30 MB memory limit instead of storing a full 156-hour grid.
    static let maximumStoredHours = 24

    struct Hour: Codable, Hashable, Sendable {
        var date: Date
        var temperature: Double
        var stamp: ProductStamp? = nil
    }

    var location: WeatherLocation
    var temperature: Double?
    /// Provider selected for the current conditions stored above. Older
    /// snapshots decode this as nil because provenance was not stored yet.
    var currentProvider: String?
    var conditionDescription: String?
    var condition: WeatherCondition?
    var high: Double?
    var low: Double?
    var hours: [Hour]
    var solar: SolarWeather?
    var asOf: Date
    // Optional for snapshots written by earlier versions of the app.
    var currentStamp: ProductStamp?
    var hourlyStamp: ProductStamp?
    var dailyStamp: ProductStamp?
    var highStamp: ProductStamp?
    var lowStamp: ProductStamp?

    struct ProductStamp: Codable, Hashable, Sendable {
        let validatedAt: Date
        let sourceAt: Date
        let expiresAt: Date
        // Nil decodes safely for stamps written before this distinction existed.
        let isSourceBacked: Bool?

        init(validation: WeatherValidationMetadata, sourceAt: Date, expiresAt: Date) {
            validatedAt = validation.validatedAt
            self.sourceAt = sourceAt
            self.expiresAt = expiresAt
            isSourceBacked = true
        }

        init(validatedAt: Date, expiresAt: Date) {
            self.validatedAt = validatedAt
            sourceAt = validatedAt
            self.expiresAt = expiresAt
            isSourceBacked = false
        }

        func isValid(at date: Date) -> Bool {
            expiresAt > date && sourceAt <= date.addingTimeInterval(10 * 60)
                && validatedAt <= date.addingTimeInterval(10 * 60)
        }

        func isNewer(than other: ProductStamp) -> Bool {
            if (isSourceBacked == true) != (other.isSourceBacked == true) {
                return isSourceBacked == true
            }
            return sourceAt > other.sourceAt || (sourceAt == other.sourceAt && validatedAt > other.validatedAt)
        }
    }

    /// Builds from fresh screen state only; unavailable products stay empty
    /// rather than being filled with placeholder values.
    init?(state: WeatherScreenState, asOf: Date) {
        let currentValidation = state.current.validation
        let provider = currentValidation?.provider
        let current = Self.allowsCurrentConditions(from: provider)
            && (provider == .mock || currentValidation?.sourceObservedAt != nil)
            ? state.current.value
            : nil
        let hourlyValidation = state.hourly.validation
        let dailyValidation = state.daily.validation
        let hourly = Self.allowsForecast(from: hourlyValidation) ? (state.hourly.value ?? []) : []
        let upcomingHourly = hourly.filter { $0.date > asOf }
        let cappedHourly = Array(
            (upcomingHourly.isEmpty ? hourly : upcomingHourly)
                .sorted { $0.date < $1.date }
                .prefix(Self.maximumStoredHours)
        )
        var calendar = Calendar(identifier: .gregorian)
        let timeZone = state.timeZoneIdentifier.flatMap(TimeZone.init(identifier:))
            ?? (dailyValidation?.provider == .mock ? .current : nil)
        if let timeZone { calendar.timeZone = timeZone }
        let today = timeZone != nil && Self.allowsForecast(from: dailyValidation)
            ? state.daily.value?.first { calendar.isDate($0.date, inSameDayAs: asOf) }
            : nil
        guard current != nil || !cappedHourly.isEmpty || today != nil else { return nil }
        location = state.location
        temperature = current?.temperature
        currentProvider = current == nil ? nil : provider?.rawValue
        // The widget has room for real conditions only, not the generic
        // placeholder used when a station sends no text.
        conditionDescription = current?.conditionDescription == NWSMapper.genericObservationDescription
            ? nil
            : current?.conditionDescription
        condition = current?.condition
        high = today?.daytimeHigh
        low = today?.overnightLow
        hours = cappedHourly.map { item in
            var hour = Hour(date: item.date, temperature: item.temperature)
            if let validation = hourlyValidation {
                let issuedAt = validation.sourceIssuedAt ?? validation.validatedAt
                let periodEnd = item.source.validTo ?? item.date.addingTimeInterval(3600)
                hour.stamp = ProductStamp(
                    validation: validation,
                    sourceAt: issuedAt,
                    expiresAt: min(periodEnd, issuedAt.addingTimeInterval(12 * 60 * 60))
                )
            }
            return hour
        }
        solar = state.solarEvents.value
        self.asOf = asOf
        if let validation = state.current.validation, current != nil {
            let observedAt = validation.sourceObservedAt ?? validation.validatedAt
            let expiresAt = min(validation.expiresAt ?? .distantFuture, observedAt.addingTimeInterval(90 * 60))
            currentStamp = ProductStamp(validation: validation, sourceAt: observedAt, expiresAt: expiresAt)
        } else {
            currentStamp = nil
        }
        if let validation = state.hourly.validation, !cappedHourly.isEmpty {
            let issuedAt = validation.sourceIssuedAt ?? validation.validatedAt
            let coverageEnd = cappedHourly.map { $0.source.validTo ?? $0.date.addingTimeInterval(3600) }.max() ?? asOf
            hourlyStamp = ProductStamp(
                validation: validation,
                sourceAt: issuedAt,
                expiresAt: min(coverageEnd, issuedAt.addingTimeInterval(12 * 60 * 60))
            )
        } else {
            hourlyStamp = nil
        }
        if let validation = state.daily.validation, let today {
            let issuedAt = validation.sourceIssuedAt ?? validation.validatedAt
            let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: asOf)) ?? asOf
            let periodEnd = today.source.validTo ?? midnight
            let stamp = ProductStamp(
                validation: validation,
                sourceAt: issuedAt,
                expiresAt: min(midnight, periodEnd, issuedAt.addingTimeInterval(12 * 60 * 60))
            )
            dailyStamp = stamp
            highStamp = high == nil ? nil : stamp
            lowStamp = low == nil ? nil : stamp
        } else {
            dailyStamp = nil
            highStamp = nil
            lowStamp = nil
        }
    }

    init(
        location: WeatherLocation,
        temperature: Double?,
        conditionDescription: String?,
        condition: WeatherCondition?,
        high: Double?,
        low: Double?,
        hours: [Hour],
        solar: SolarWeather? = nil,
        currentProvider: WeatherProvider? = nil,
        asOf: Date
    ) {
        self.location = location
        self.temperature = temperature
        self.currentProvider = currentProvider?.rawValue
        self.conditionDescription = conditionDescription
        self.condition = condition
        self.high = high
        self.low = low
        self.hours = hours
        self.solar = solar
        self.asOf = asOf
        currentStamp = nil
        hourlyStamp = nil
        dailyStamp = nil
        highStamp = nil
        lowStamp = nil
    }

    /// Current values from old snapshots have no source metadata. Keep their
    /// NWS forecasts, but only retain a current temperature when its provider
    /// is known to be NWS or deterministic preview data.
    var widgetDisplaySnapshot: WidgetWeatherSnapshot? {
        var snapshot = self
        guard Self.allowsCurrentConditions(from: currentProvider) else {
            snapshot.temperature = nil
            snapshot.currentProvider = nil
            snapshot.conditionDescription = nil
            snapshot.condition = nil
            guard !snapshot.hours.isEmpty || snapshot.high != nil || snapshot.low != nil else {
                return nil
            }
            return snapshot
        }

        return snapshot
    }

    /// Applies product-specific expiry without refreshing the age of retained values.
    func displayable(at date: Date) -> WidgetWeatherSnapshot? {
        guard var snapshot = widgetDisplaySnapshot else { return nil }
        let current = snapshot.currentStamp ?? ProductStamp(
            validatedAt: snapshot.asOf,
            expiresAt: snapshot.asOf.addingTimeInterval(15 * 60)
        )
        let hourly = snapshot.hourlyStamp ?? ProductStamp(
            validatedAt: snapshot.asOf,
            expiresAt: snapshot.asOf.addingTimeInterval(12 * 60 * 60)
        )
        // Legacy daily snapshots don't carry the location's forecast day or
        // time zone, so their high and low cannot safely be labeled today.
        let high = snapshot.highStamp ?? snapshot.dailyStamp
        let low = snapshot.lowStamp ?? snapshot.dailyStamp
        if !current.isValid(at: date) {
            snapshot.temperature = nil
            snapshot.currentProvider = nil
            snapshot.conditionDescription = nil
            snapshot.condition = nil
        }
        snapshot.hours = snapshot.hours.compactMap { hour in
            var hour = hour
            let stamp = hour.stamp ?? hourly
            guard hour.date > date, stamp.isValid(at: date) else { return nil }
            hour.stamp = stamp
            return hour
        }
        if high.map({ !$0.isValid(at: date) }) ?? true {
            snapshot.high = nil
        }
        if low.map({ !$0.isValid(at: date) }) ?? true {
            snapshot.low = nil
        }
        guard snapshot.temperature != nil || !snapshot.hours.isEmpty || snapshot.high != nil || snapshot.low != nil else {
            return nil
        }
        snapshot.currentStamp = snapshot.temperature == nil ? nil : current
        snapshot.hourlyStamp = snapshot.hours.compactMap(\.stamp).min { $0.validatedAt < $1.validatedAt }
        snapshot.highStamp = snapshot.high == nil ? nil : high
        snapshot.lowStamp = snapshot.low == nil ? nil : low
        snapshot.dailyStamp = [snapshot.highStamp, snapshot.lowStamp].compactMap { $0 }
            .min { $0.validatedAt < $1.validatedAt }
        snapshot.asOf = ([snapshot.currentStamp, snapshot.highStamp, snapshot.lowStamp]
            .compactMap { $0?.validatedAt } + snapshot.hours.compactMap { $0.stamp?.validatedAt })
            .min() ?? snapshot.asOf
        return snapshot
    }

    /// Combines independent partial updates for the same place, keeping the
    /// most recent source for each product.
    func merging(_ other: WidgetWeatherSnapshot, at date: Date) -> WidgetWeatherSnapshot {
        guard WeatherRequestLocationKey(location) == WeatherRequestLocationKey(other.location) else { return self }
        guard let incoming = other.displayable(at: date) else { return self }
        guard var result = displayable(at: date) else { return incoming }

        if let incomingStamp = incoming.currentStamp,
           result.currentStamp.map({ incomingStamp.isNewer(than: $0) }) ?? true {
            result.temperature = incoming.temperature
            result.currentProvider = incoming.currentProvider
            result.conditionDescription = incoming.conditionDescription
            result.condition = incoming.condition
            result.currentStamp = incomingStamp
        }
        var hoursByDate = Dictionary(result.hours.map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
        for hour in incoming.hours {
            guard let incomingStamp = hour.stamp else { continue }
            if let existing = hoursByDate[hour.date], let oldStamp = existing.stamp,
               !incomingStamp.isNewer(than: oldStamp) { continue }
            hoursByDate[hour.date] = hour
        }
        result.hours = Array(
            hoursByDate.values
                .sorted { $0.date < $1.date }
                .prefix(Self.maximumStoredHours)
        )
        result.hourlyStamp = result.hours.compactMap(\.stamp).min { $0.validatedAt < $1.validatedAt }
        if let incomingStamp = incoming.highStamp,
           result.highStamp.map({ incomingStamp.isNewer(than: $0) }) ?? true {
            result.high = incoming.high
            result.highStamp = incomingStamp
        }
        if let incomingStamp = incoming.lowStamp,
           result.lowStamp.map({ incomingStamp.isNewer(than: $0) }) ?? true {
            result.low = incoming.low
            result.lowStamp = incomingStamp
        }
        result.dailyStamp = [result.highStamp, result.lowStamp].compactMap { $0 }
            .min { $0.validatedAt < $1.validatedAt }
        result.asOf = ([result.currentStamp, result.highStamp, result.lowStamp]
            .compactMap { $0?.validatedAt } + result.hours.compactMap { $0.stamp?.validatedAt })
            .min() ?? result.asOf
        return result
    }

    private static func allowsForecast(from validation: WeatherValidationMetadata?) -> Bool {
        guard let validation else { return false }
        return validation.provider == .mock
            || (validation.provider == .nwsForecast && validation.sourceIssuedAt != nil)
    }

    private static func allowsCurrentConditions(from provider: WeatherProvider?) -> Bool {
        provider == .nwsObservation || provider == .mock
    }

    private static func allowsCurrentConditions(from provider: String?) -> Bool {
        provider == WeatherProvider.nwsObservation.rawValue || provider == WeatherProvider.mock.rawValue
    }

    /// The next `count` whole hours after `date`.
    func upcomingHours(after date: Date, count: Int = 3) -> [Hour] {
        Array(hours.filter { $0.date > date }.prefix(count))
    }

    static func combining(
        _ snapshots: [WidgetWeatherSnapshot?],
        for location: WeatherLocation,
        at date: Date
    ) -> WidgetWeatherSnapshot? {
        let key = WeatherRequestLocationKey(location)
        let displayable = snapshots
            .compactMap { $0 }
            .filter { WeatherRequestLocationKey($0.location) == key }
            .compactMap { $0.displayable(at: date) }
        return displayable.dropFirst().reduce(displayable.first) { combined, next in
            combined?.merging(next, at: date) ?? next
        }
    }
}

/// Collects independently delivered weather products for background consumers.
@MainActor
final class WidgetWeatherRefreshCollector {
    private(set) var state: WeatherScreenState

    init(location: WeatherLocation) {
        state = WeatherScreenState(location: location)
    }

    func receive(_ update: WeatherProductUpdate) {
        switch update.event {
        case let .routeRevision(revision, timeZoneIdentifier):
            if let oldRevision = state.routeRevision, oldRevision != revision {
                state.hourly = .loading
                state.daily = .loading
            }
            state.routeRevision = revision
            state.timeZoneIdentifier = timeZoneIdentifier
        case let .current(value):
            if value.value != nil || state.current.value == nil { state.current = value }
        case let .hourly(value):
            if value.value?.isEmpty == false || state.hourly.value == nil { state.hourly = value }
        case let .daily(value):
            if value.value?.isEmpty == false || state.daily.value == nil { state.daily = value }
        case let .minutePrecipitation(value): state.minutePrecipitation = value
        case let .solarEvents(value): state.solarEvents = value
        default: break
        }
    }
}

/// Bookkeeping so each alert and each precipitation start notifies once.
struct WeatherNotifierState: Codable, Hashable, Sendable {
    /// Alert ID → when it can be forgotten.
    var notifiedAlerts: [String: Date] = [:]
    var lastPrecipitationNotificationAt: Date?
}

struct SharedWeatherSettings: @unchecked Sendable {
    private enum Key {
        static let homePlaceID = "shared.homePlaceID"
        static let homePlace = "shared.homePlace"
        static let unitSystem = "shared.unitSystem"
        static let widgetSnapshot = "shared.widgetSnapshot"
        static let widgetExtensionSnapshot = "shared.widgetExtensionSnapshot"
        static let notificationPreferences = "shared.notificationPreferences"
        static let notifierState = "shared.notifierState"
        static let pushToken = "shared.pushToken"
        static let serverAlertsRegistered = "shared.serverAlertsRegistered"
        static let registrationFingerprint = "shared.registrationFingerprint"
        static let registeredAt = "shared.registeredAt"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = PlainSkyShared.defaults) {
        self.defaults = defaults
    }

    /// The saved place chosen for notifications and the widget; nil means
    /// "follow Current Location".
    var homePlaceID: UUID? {
        get { defaults.string(forKey: Key.homePlaceID).flatMap(UUID.init(uuidString:)) }
        nonmutating set { defaults.set(newValue?.uuidString, forKey: Key.homePlaceID) }
    }

    /// Resolved copy of the home place so the widget and background task
    /// have coordinates without the app's saved-place list.
    var homePlace: WeatherLocation? {
        get { decode(WeatherLocation.self, key: Key.homePlace) }
        nonmutating set { encode(newValue, key: Key.homePlace) }
    }

    var unitSystem: WeatherUnitSystem {
        get { defaults.string(forKey: Key.unitSystem).flatMap(WeatherUnitSystem.init(rawValue:)) ?? .us }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Key.unitSystem) }
    }

    var widgetSnapshot: WidgetWeatherSnapshot? {
        get { decode(WidgetWeatherSnapshot.self, key: Key.widgetSnapshot) }
        nonmutating set { encode(newValue, key: Key.widgetSnapshot) }
    }

    /// The app and widget write separate values so simultaneous processes
    /// cannot overwrite each other's partial refresh.
    var widgetExtensionSnapshot: WidgetWeatherSnapshot? {
        get { decode(WidgetWeatherSnapshot.self, key: Key.widgetExtensionSnapshot) }
        nonmutating set { encode(newValue, key: Key.widgetExtensionSnapshot) }
    }

    func displayableWidgetSnapshot(at date: Date) -> WidgetWeatherSnapshot? {
        guard let place = homePlace else { return nil }
        return WidgetWeatherSnapshot.combining(
            [widgetSnapshot, widgetExtensionSnapshot],
            for: place,
            at: date
        )
    }

    var notificationPreferences: WeatherNotificationPreferences {
        get { decode(WeatherNotificationPreferences.self, key: Key.notificationPreferences) ?? .init() }
        nonmutating set { encode(newValue, key: Key.notificationPreferences) }
    }

    var notifierState: WeatherNotifierState {
        get { decode(WeatherNotifierState.self, key: Key.notifierState) ?? .init() }
        nonmutating set { encode(newValue, key: Key.notifierState) }
    }

    /// Hex APNs device token for this install.
    var pushToken: String? {
        get { defaults.string(forKey: Key.pushToken) }
        nonmutating set { defaults.set(newValue, forKey: Key.pushToken) }
    }

    /// True once the alerts server accepted this device, so on-device alert
    /// checks stand down and alerts are not delivered twice.
    var serverAlertsRegistered: Bool {
        get { defaults.bool(forKey: Key.serverAlertsRegistered) }
        nonmutating set { defaults.set(newValue, forKey: Key.serverAlertsRegistered) }
    }

    var registrationFingerprint: String? {
        get { defaults.string(forKey: Key.registrationFingerprint) }
        nonmutating set { defaults.set(newValue, forKey: Key.registrationFingerprint) }
    }

    var registeredAt: Date? {
        get { defaults.object(forKey: Key.registeredAt) as? Date }
        nonmutating set { defaults.set(newValue, forKey: Key.registeredAt) }
    }

    private func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return SharedJSONCoders.shared.decode(type, from: data)
    }

    private func encode<T: Encodable>(_ value: T?, key: String) {
        guard let value, let data = SharedJSONCoders.shared.encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}

/// Reuses a single JSONEncoder/JSONDecoder behind lightweight unfair locks so
/// repeated App Group UserDefaults reads/writes avoid per-call coder allocations
/// while remaining thread-safe across main-actor and background callers.
private final class SharedJSONCoders: @unchecked Sendable {
    static let shared = SharedJSONCoders()

    private let encodeLock = OSAllocatedUnfairLock()
    private let decodeLock = OSAllocatedUnfairLock()
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    func encode<T: Encodable>(_ value: T) -> Data? {
        encodeLock.withLockUnchecked {
            try? encoder.encode(value)
        }
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? {
        decodeLock.withLockUnchecked {
            try? decoder.decode(type, from: data)
        }
    }
}
