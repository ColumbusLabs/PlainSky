import XCTest
@testable import PlainSky

@MainActor
final class WeatherPreferencesTests: XCTestCase {
    func testLocationsAndUnitsRoundTrip() throws {
        let suite = "WeatherPreferencesTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = WeatherPreferences(defaults: defaults)
        let location = WeatherLocation(
            name: "Columbus",
            region: "Indiana",
            latitude: 39.2014,
            longitude: -85.9214
        )

        preferences.saveSavedLocations([location])
        preferences.saveLastLocation(location)
        preferences.saveUnitSystem(.metric)
        preferences.saveAppearance(.dark)

        XCTAssertEqual(preferences.loadSavedLocations(), [location])
        XCTAssertEqual(preferences.loadLastLocation(), location)
        XCTAssertEqual(preferences.loadUnitSystem(), .metric)
        XCTAssertEqual(preferences.loadAppearance(), .dark)
    }

    func testAppearanceModeDisplayNamesAndColorSchemes() {
        XCTAssertEqual(AppearanceMode.system.displayName, "System")
        XCTAssertNil(AppearanceMode.system.colorScheme)
        XCTAssertEqual(AppearanceMode.light.displayName, "Light")
        XCTAssertEqual(AppearanceMode.light.colorScheme, .light)
        XCTAssertEqual(AppearanceMode.dark.displayName, "Dark")
        XCTAssertEqual(AppearanceMode.dark.colorScheme, .dark)
    }

    func testMissingPreferencesReturnNilInsteadOfInventingValues() throws {
        let suite = "WeatherPreferencesEmptyTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = WeatherPreferences(defaults: defaults)

        XCTAssertNil(preferences.loadSavedLocations())
        XCTAssertNil(preferences.loadLastLocation())
        XCTAssertNil(preferences.loadUnitSystem())
        XCTAssertNil(preferences.loadAppearance())
        XCTAssertNil(preferences.loadCachedSnapshot())
    }

    func testCachedSnapshotsAreKeptPerLocation() throws {
        let suite = "WeatherPreferencesPerLocationTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = WeatherPreferences(defaults: defaults)
        let first = MockWeather.snapshot
        var second = MockWeather.snapshot
        second.location = WeatherLocation(name: "Pensacola", region: "Florida", latitude: 30.4, longitude: -87.2)

        preferences.saveCachedSnapshot(first)
        preferences.saveCachedSnapshot(second)

        XCTAssertEqual(preferences.loadCachedSnapshot()?.location.id, second.location.id)
        XCTAssertEqual(preferences.loadCachedSnapshot(for: first.location.id)?.location.id, first.location.id)
        XCTAssertEqual(preferences.loadCachedSnapshot(for: second.location.id)?.location.id, second.location.id)
        XCTAssertNil(preferences.loadCachedSnapshot(for: UUID()))
    }

    func testCachedSnapshotRoundTrips() throws {
        let suite = "WeatherPreferencesSnapshotTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = WeatherPreferences(defaults: defaults)
        var snapshot = MockWeather.snapshot
        snapshot.availability[.alerts] = .loading
        snapshot.availability[.radar] = .unsupported("Radar is not connected in this test.")

        preferences.saveCachedSnapshot(snapshot)

        let loaded = try XCTUnwrap(preferences.loadCachedSnapshot())
        XCTAssertEqual(loaded.location, snapshot.location)
        XCTAssertEqual(loaded.current, snapshot.current)
        XCTAssertEqual(loaded.availability, snapshot.availability)
        XCTAssertEqual(loaded.hourly, snapshot.hourly)
        XCTAssertEqual(loaded.daily, snapshot.daily)
        XCTAssertEqual(loaded.minutePrecipitation, snapshot.minutePrecipitation)
        XCTAssertEqual(loaded.alerts, snapshot.alerts)
        XCTAssertEqual(loaded.solar, snapshot.solar)
        XCTAssertEqual(
            loaded.fetchedAt.timeIntervalSinceReferenceDate,
            snapshot.fetchedAt.timeIntervalSinceReferenceDate,
            accuracy: 0.001
        )
    }
}
