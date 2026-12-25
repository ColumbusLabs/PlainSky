import Foundation
import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: Self { self }

    var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@MainActor
struct WeatherPreferences {
    static let live = WeatherPreferences(defaults: .standard)

    private enum Key {
        static let savedLocations = "weather.savedLocations"
        static let lastLocation = "weather.lastLocation"
        static let unitSystem = "weather.unitSystem"
        static let appearance = "weather.appearance"
        static let cachedSnapshot = "weather.cachedSnapshot"
        static let cachedSnapshotsByLocation = "weather.cachedSnapshotsByLocation"
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func loadSavedLocations() -> [WeatherLocation]? {
        guard let data = defaults.data(forKey: Key.savedLocations) else { return nil }
        return try? decoder.decode([WeatherLocation].self, from: data)
    }

    func saveSavedLocations(_ locations: [WeatherLocation]) {
        guard let data = try? encoder.encode(locations) else { return }
        defaults.set(data, forKey: Key.savedLocations)
    }

    func loadLastLocation() -> WeatherLocation? {
        guard let data = defaults.data(forKey: Key.lastLocation) else { return nil }
        return try? decoder.decode(WeatherLocation.self, from: data)
    }

    func saveLastLocation(_ location: WeatherLocation) {
        guard let data = try? encoder.encode(location) else { return }
        defaults.set(data, forKey: Key.lastLocation)
    }

    func loadUnitSystem() -> WeatherUnitSystem? {
        guard let rawValue = defaults.string(forKey: Key.unitSystem) else { return nil }
        return WeatherUnitSystem(rawValue: rawValue)
    }

    func saveUnitSystem(_ unitSystem: WeatherUnitSystem) {
        defaults.set(unitSystem.rawValue, forKey: Key.unitSystem)
    }

    func loadAppearance() -> AppearanceMode? {
        guard let rawValue = defaults.string(forKey: Key.appearance) else { return nil }
        return AppearanceMode(rawValue: rawValue)
    }

    func saveAppearance(_ appearance: AppearanceMode) {
        defaults.set(appearance.rawValue, forKey: Key.appearance)
    }

    func loadCachedSnapshot() -> WeatherSnapshot? {
        guard let data = defaults.data(forKey: Key.cachedSnapshot) else { return nil }
        return try? decoder.decode(WeatherSnapshot.self, from: data)
    }

    func loadCachedSnapshot(for locationID: UUID) -> WeatherSnapshot? {
        loadCachedSnapshotsByLocation()[locationID.uuidString]
    }

    func saveCachedSnapshot(_ snapshot: WeatherSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: Key.cachedSnapshot)

        var byLocation = loadCachedSnapshotsByLocation()
        byLocation[snapshot.location.id.uuidString] = snapshot

        if byLocation.count > Self.maximumCachedLocations {
            let newest = byLocation
                .sorted { $0.value.fetchedAt > $1.value.fetchedAt }
                .prefix(Self.maximumCachedLocations)
            byLocation = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }

        guard let byLocationData = try? encoder.encode(byLocation) else { return }
        defaults.set(byLocationData, forKey: Key.cachedSnapshotsByLocation)
    }

    private static let maximumCachedLocations = 5

    private func loadCachedSnapshotsByLocation() -> [String: WeatherSnapshot] {
        guard let data = defaults.data(forKey: Key.cachedSnapshotsByLocation),
              let decoded = try? decoder.decode([String: WeatherSnapshot].self, from: data) else {
            return [:]
        }
        return decoded
    }
}
