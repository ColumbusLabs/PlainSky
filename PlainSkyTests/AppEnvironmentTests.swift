import UIKit
import XCTest
@testable import PlainSky

final class AppEnvironmentTests: XCTestCase {
    func testNormalLaunchUsesAssignedNWSNOAAAndWeatherKitSources() {
        XCTAssertEqual(AppEnvironment.dataMode(for: ["PlainSky"]), .liveNWSWeatherKit)
    }

    func testLiveNWSArgumentDisablesWeatherKitForDiagnostics() {
        XCTAssertEqual(
            AppEnvironment.dataMode(for: ["PlainSky", "--live-nws"]),
            .liveNWS
        )
    }

    func testPreviewArgumentTakesPriority() {
        XCTAssertEqual(
            AppEnvironment.dataMode(for: ["PlainSky", "--live-nws", "--preview-data"]),
            .preview
        )
    }

    @MainActor
    func testLiveStoreRestoresPreferencesButNeverDisplaysCachedWeather() throws {
        let suite = "AppEnvironmentFreshStartupTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let preferences = WeatherPreferences(defaults: defaults)
        let selected = WeatherLocation(
            name: "Home",
            region: "Indiana",
            latitude: 39.17,
            longitude: -86.52
        )
        var staleSnapshot = MockWeather.snapshot
        staleSnapshot.location = selected
        staleSnapshot.current.temperature = 99
        staleSnapshot.fetchedAt = Date()
        preferences.saveCachedSnapshot(staleSnapshot)
        preferences.saveLastLocation(selected)

        let store = AppEnvironment.makeLiveWeatherStore(
            includeWeatherKit: false,
            preferences: preferences
        )

        XCTAssertEqual(store.screenState.location, selected)
        XCTAssertEqual(store.location, selected)
        XCTAssertTrue(store.current.isLoading)
        XCTAssertTrue(store.hourly.isLoading)
        XCTAssertTrue(store.daily.isLoading)
        XCTAssertTrue(store.alerts.isLoading)
        XCTAssertNil(store.current.value)
        XCTAssertTrue(store.snapshot.hourly.isEmpty)
        XCTAssertTrue(store.snapshot.daily.isEmpty)
        XCTAssertTrue(store.snapshot.minutePrecipitation.isEmpty)
    }

    @MainActor
    func testFreshLiveStoreAlignsDefaultLocationWithSavedCurrentLocation() throws {
        let suite = "AppEnvironmentDefaultSelectionTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AppEnvironment.makeLiveWeatherStore(
            includeWeatherKit: false,
            preferences: WeatherPreferences(defaults: defaults)
        )

        let selected = store.savedLocations.filter { store.isSelectedLocation($0) }
        XCTAssertEqual(selected.count, 1)
        XCTAssertTrue(selected[0].isCurrentLocation)
        XCTAssertEqual(store.location.id, selected[0].id)
    }

    func testProminentButtonFillMeetsWCAGAAContrastAgainstWhiteInLightAndDarkModes() throws {
        let styles: [(String, UIUserInterfaceStyle, UIAccessibilityContrast)] = [
            ("Light", .light, .normal),
            ("Dark", .dark, .normal),
            ("Light High Contrast", .light, .high),
            ("Dark High Contrast", .dark, .high)
        ]

        let uiColor = UIColor(WeatherTheme.prominentButtonFill)
        for (label, style, contrast) in styles {
            let traits = UITraitCollection(mutations: { mutable in
                mutable.userInterfaceStyle = style
                mutable.accessibilityContrast = contrast
            })
            let resolved = uiColor.resolvedColor(with: traits)
            var r: CGFloat = 0
            var g: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            XCTAssertTrue(resolved.getRed(&r, green: &g, blue: &b, alpha: &a))

            func linear(_ c: CGFloat) -> Double {
                let v = Double(c)
                return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            let contrastRatio = (1.0 + 0.05) / (luminance + 0.05)

            XCTAssertGreaterThanOrEqual(
                contrastRatio,
                4.5,
                "\(label) prominentButtonFill contrast against white was \(contrastRatio):1, below WCAG AA 4.5:1."
            )
        }
    }
}
