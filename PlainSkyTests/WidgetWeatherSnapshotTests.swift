import XCTest
@testable import PlainSky

final class WidgetWeatherSnapshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let fixtureLocation = WeatherLocation(name: "Home", region: "IN", latitude: 39.7, longitude: -86.1)

    func testSnapshotDropsWeatherKitCurrentAndKeepsNWSForecasts() throws {
        var weather = MockWeather.snapshot
        weather.current.source.provider = .weatherKit
        weather.current.temperature = 91
        weather.current.conditionDescription = "Apple condition"
        weather.fetchedAt = now
        weather.daily[0].date = now

        let snapshot = try XCTUnwrap(WidgetWeatherSnapshot(
            state: WeatherScreenState(preview: weather),
            asOf: now
        ))

        XCTAssertNil(snapshot.temperature)
        XCTAssertNil(snapshot.conditionDescription)
        XCTAssertNil(snapshot.condition)
        XCTAssertNil(snapshot.currentProvider)
        XCTAssertFalse(snapshot.hours.isEmpty)
        XCTAssertEqual(snapshot.high, weather.daily.first?.daytimeHigh)
        XCTAssertEqual(snapshot.low, weather.daily.first?.overnightLow)
    }

    func testSnapshotKeepsNWSCurrentWithProviderProvenance() throws {
        var weather = MockWeather.snapshot
        weather.current.source.provider = .nwsObservation
        weather.fetchedAt = now

        let snapshot = try XCTUnwrap(WidgetWeatherSnapshot(
            state: WeatherScreenState(preview: weather),
            asOf: now
        ))

        XCTAssertEqual(snapshot.temperature, weather.current.temperature)
        XCTAssertEqual(snapshot.conditionDescription, weather.current.conditionDescription)
        XCTAssertEqual(snapshot.currentProvider, WeatherProvider.nwsObservation.rawValue)
    }

    func testLegacySnapshotWithoutProviderDropsAmbiguousCurrentButKeepsForecasts() throws {
        let original = WidgetWeatherSnapshot(
            location: MockWeather.snapshot.location,
            temperature: 91,
            conditionDescription: "Unattributed current conditions",
            condition: .clear,
            high: 80,
            low: 60,
            hours: [.init(date: now.addingTimeInterval(3_600), temperature: 72)],
            currentProvider: .nwsObservation,
            asOf: now
        )
        let encoded = try JSONEncoder().encode(original)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "currentProvider")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let legacy = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: legacyData)
        XCTAssertNil(legacy.currentProvider)
        XCTAssertEqual(legacy.temperature, 91, "Decoding remains backward compatible.")

        let displayable = try XCTUnwrap(legacy.widgetDisplaySnapshot)
        XCTAssertNil(displayable.temperature)
        XCTAssertNil(displayable.conditionDescription)
        XCTAssertNil(displayable.condition)
        XCTAssertEqual(displayable.high, 80)
        XCTAssertEqual(displayable.low, 60)
        XCTAssertEqual(displayable.hours, original.hours)
    }

    func testCachedWeatherKitCurrentIsRemovedEvenWhenProvenanceIsPresent() throws {
        let snapshot = WidgetWeatherSnapshot(
            location: MockWeather.snapshot.location,
            temperature: 91,
            conditionDescription: "Apple condition",
            condition: .clear,
            high: 80,
            low: 60,
            hours: [],
            currentProvider: .weatherKit,
            asOf: now
        )

        let displayable = try XCTUnwrap(snapshot.widgetDisplaySnapshot)
        XCTAssertNil(displayable.temperature)
        XCTAssertNil(displayable.conditionDescription)
        XCTAssertNil(displayable.condition)
        XCTAssertNil(displayable.currentProvider)
        XCTAssertEqual(displayable.high, 80)
        XCTAssertEqual(displayable.low, 60)
    }

    func testPartialRefreshPreservesValidForecastsAndOriginalTimes() throws {
        let originalState = fixtureState()
        let original = try XCTUnwrap(WidgetWeatherSnapshot(state: originalState, asOf: now))
        var currentOnly = fixtureState(validatedAt: now.addingTimeInterval(300))
        currentOnly.current.valueForTestTemperature(80)
        currentOnly.hourly = .unavailable("Hourly forecast failed")
        currentOnly.daily = .unavailable("Daily forecast failed")
        let updated = try XCTUnwrap(WidgetWeatherSnapshot(state: currentOnly, asOf: now.addingTimeInterval(300)))

        let merged = original.merging(updated, at: now.addingTimeInterval(300))
        XCTAssertEqual(merged.temperature, 80)
        XCTAssertEqual(merged.high, original.high)
        XCTAssertEqual(merged.low, original.low)
        XCTAssertEqual(merged.hours, original.hours)
        XCTAssertEqual(merged.hourlyStamp?.validatedAt, now)
        XCTAssertEqual(merged.dailyStamp?.validatedAt, now)
        XCTAssertEqual(merged.asOf, now)
    }

    func testLateOlderResultsCannotReplaceNewerProducts() throws {
        let newer = try XCTUnwrap(WidgetWeatherSnapshot(
            state: fixtureState(validatedAt: now.addingTimeInterval(300)), asOf: now.addingTimeInterval(300)
        ))
        var oldState = fixtureState()
        oldState.current.valueForTestTemperature(9)
        let older = try XCTUnwrap(WidgetWeatherSnapshot(state: oldState, asOf: now))
        let merged = newer.merging(older, at: now.addingTimeInterval(300))
        XCTAssertEqual(merged.temperature, newer.temperature)
        XCTAssertEqual(merged.currentStamp, newer.currentStamp)
    }

    func testForecastSurvivesMissingObservationAndExpiresIndependently() throws {
        var state = fixtureState()
        state.current = .unavailable("No observation")
        let forecast = try XCTUnwrap(WidgetWeatherSnapshot(state: state, asOf: now))
        let visible = try XCTUnwrap(forecast.displayable(at: now.addingTimeInterval(3600)))
        XCTAssertNil(visible.temperature)
        XCTAssertNotNil(visible.high)
        XCTAssertEqual(visible.hours.count, 2)
        XCTAssertNil(forecast.displayable(at: now.addingTimeInterval(12 * 3600)))
    }

    func testSeparateWriterCachesMergeOnlyForHomeLocation() throws {
        let suite = "WidgetWeatherSnapshotTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SharedWeatherSettings(defaults: defaults)
        var first = fixtureState()
        let home = first.location
        first.current = .unavailable("No observation")
        settings.homePlace = home
        settings.widgetSnapshot = try XCTUnwrap(WidgetWeatherSnapshot(state: first, asOf: now))
        var second = fixtureState(validatedAt: now.addingTimeInterval(300))
        second.hourly = .unavailable("No hourly")
        second.daily = .unavailable("No daily")
        settings.widgetExtensionSnapshot = try XCTUnwrap(WidgetWeatherSnapshot(state: second, asOf: now.addingTimeInterval(300)))
        let combined = try XCTUnwrap(settings.displayableWidgetSnapshot(at: now.addingTimeInterval(300)))
        XCTAssertNotNil(combined.temperature)
        XCTAssertNotNil(combined.high)
        XCTAssertEqual(combined.hours.count, 3)

        settings.homePlace = WeatherLocation(name: "Other", region: "IN", latitude: 40, longitude: -86)
        XCTAssertNil(settings.displayableWidgetSnapshot(at: now.addingTimeInterval(300)))
    }

    func testMissingSourceDatesDoNotTurnUnverifiedProductsIntoFreshWidgetData() {
        var state = fixtureState()
        if case let .available(value, _) = state.current {
            state.current = .available(value, WeatherValidationMetadata(provider: .nwsObservation, validatedAt: now))
        }
        if case let .available(value, _) = state.hourly {
            state.hourly = .available(value, WeatherValidationMetadata(provider: .nwsForecast, validatedAt: now))
        }
        state.daily = .unavailable("No daily")
        XCTAssertNil(WidgetWeatherSnapshot(state: state, asOf: now))
    }

    func testFutureValidationTimeDoesNotAppearFresh() throws {
        var state = fixtureState()
        let future = now.addingTimeInterval(20 * 60)
        if case let .available(value, validation) = state.current {
            state.current = .available(value, WeatherValidationMetadata(source: validation.source, validatedAt: future))
        }
        state.hourly = .unavailable("No hourly")
        state.daily = .unavailable("No daily")
        let snapshot = try XCTUnwrap(WidgetWeatherSnapshot(state: state, asOf: now))
        XCTAssertNil(snapshot.displayable(at: now))
    }

    @MainActor
    func testBackgroundCollectorRetainsForecastWithoutCurrentAndMinutePrecipitation() throws {
        let state = fixtureState()
        let context = WeatherRefreshContext(location: fixtureLocation, now: now)
        let collector = WidgetWeatherRefreshCollector(location: fixtureLocation)
        collector.receive(WeatherProductUpdate(
            identity: context.identity,
            event: .routeRevision("IND", timeZoneIdentifier: "America/Indiana/Indianapolis")
        ))
        collector.receive(WeatherProductUpdate(identity: context.identity, event: .daily(state.daily)))
        collector.receive(WeatherProductUpdate(identity: context.identity, event: .hourly(state.hourly)))
        collector.receive(WeatherProductUpdate(
            identity: context.identity,
            event: .hourly(.unavailable("Later hourly request failed"))
        ))
        collector.receive(WeatherProductUpdate(
            identity: context.identity,
            event: .daily(.unavailable("Later daily request failed"))
        ))
        collector.receive(WeatherProductUpdate(
            identity: context.identity,
            event: .current(.unavailable("No observation"))
        ))
        let minute = WeatherScreenState(preview: MockWeather.snapshot).minutePrecipitation
        collector.receive(WeatherProductUpdate(identity: context.identity, event: .minutePrecipitation(minute)))

        XCTAssertEqual(collector.state.timeZoneIdentifier, "America/Indiana/Indianapolis")
        XCTAssertNotNil(collector.state.minutePrecipitation.value)
        let snapshot = try XCTUnwrap(WidgetWeatherSnapshot(state: collector.state, asOf: now))
        XCTAssertNotNil(snapshot.high)
        XCTAssertFalse(snapshot.hours.isEmpty)
        XCTAssertNil(snapshot.temperature)
    }

    func testLegacyCacheCannotSupersedeSourceBackedData() throws {
        let current = try XCTUnwrap(WidgetWeatherSnapshot(state: fixtureState(), asOf: now))
        let legacy = WidgetWeatherSnapshot(
            location: fixtureLocation, temperature: 99, conditionDescription: "Legacy", condition: .rain,
            high: 99, low: 9, hours: [.init(date: now.addingTimeInterval(3600), temperature: 99)],
            currentProvider: .nwsObservation, asOf: now.addingTimeInterval(300)
        )
        let decodedLegacy = try JSONDecoder().decode(WidgetWeatherSnapshot.self, from: JSONEncoder().encode(legacy))
        let merged = decodedLegacy.merging(current, at: now.addingTimeInterval(300))
        XCTAssertEqual(merged.temperature, current.temperature)
        XCTAssertEqual(merged.hours.first?.temperature, current.hours.first?.temperature)
        XCTAssertEqual(merged.currentStamp?.isSourceBacked, true)
        XCTAssertEqual(merged.hours.first?.stamp?.isSourceBacked, true)
        XCTAssertNil(decodedLegacy.displayable(at: now.addingTimeInterval(300))?.high)
    }

    func testPartialDailyAndHourlyUpdateRetainsOtherValidValues() throws {
        let old = try XCTUnwrap(WidgetWeatherSnapshot(state: fixtureState(), asOf: now))
        var partial = fixtureState(validatedAt: now.addingTimeInterval(300))
        if case let .available(items, validation) = partial.hourly {
            var first = items[0]
            first.temperature = 88
            partial.hourly = .available([first], validation)
        }
        if case let .available(items, validation) = partial.daily {
            var day = items[0]
            day.daytimeHigh = nil
            day.overnightLow = 44
            partial.daily = .available([day], validation)
        }
        let incoming = try XCTUnwrap(WidgetWeatherSnapshot(state: partial, asOf: now.addingTimeInterval(300)))
        let merged = old.merging(incoming, at: now.addingTimeInterval(300))
        XCTAssertEqual(merged.high, old.high)
        XCTAssertEqual(merged.low, 44)
        XCTAssertEqual(merged.hours.count, 3)
        XCTAssertEqual(merged.hours[0].temperature, 88)
        XCTAssertEqual(merged.hours[1].temperature, old.hours[1].temperature)
        XCTAssertEqual(merged.highStamp?.validatedAt, now)
        XCTAssertEqual(merged.lowStamp?.validatedAt, now.addingTimeInterval(300))
        XCTAssertEqual(merged.hours[1].stamp?.validatedAt, now)
    }

    func testDailyHighLowMatchHomeCalendarDayAndExpireAtMidnight() throws {
        let localEvening = now.addingTimeInterval(20 * 3600)
        var state = fixtureState(validatedAt: localEvening)
        state.timeZoneIdentifier = "America/Los_Angeles"
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let midnight = calendar.startOfDay(for: localEvening)
        let nextMidnight = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: midnight))
        if case let .available(items, validation) = state.daily {
            var yesterday = items[0]
            yesterday.date = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: midnight))
            yesterday.daytimeHigh = 99
            var today = items[0]
            today.date = midnight
            today.daytimeHigh = 75
            today.source.validTo = nextMidnight.addingTimeInterval(6 * 3600)
            var tomorrow = items[0]
            tomorrow.date = nextMidnight
            tomorrow.daytimeHigh = 100
            state.daily = .available([yesterday, today, tomorrow], validation)
        }
        let snapshot = try XCTUnwrap(WidgetWeatherSnapshot(state: state, asOf: localEvening))
        XCTAssertEqual(snapshot.high, 75)
        XCTAssertEqual(snapshot.highStamp?.expiresAt, nextMidnight)
        XCTAssertNil(snapshot.displayable(at: nextMidnight)?.high)

        state.timeZoneIdentifier = nil
        let missingZone = try XCTUnwrap(WidgetWeatherSnapshot(state: state, asOf: localEvening))
        XCTAssertNil(missingZone.high)
    }

    func testSnapshotCapsStoredHoursToNext24Hours() throws {
        var state = fixtureState()
        let baseValidation = try XCTUnwrap(state.hourly.validation)
        let template = try XCTUnwrap(state.hourly.value?.first)

        // Simulate a full 156-hour NWS payload starting with the current hour
        // (30 minutes before `now`) plus 155 upcoming hours.
        let fullHourly: [HourlyForecastItem] = (0..<156).map { index in
            var item = template
            let start = index == 0
                ? now.addingTimeInterval(-30 * 60)
                : now.addingTimeInterval(Double(index) * 3600)
            item.date = start
            item.temperature = 50 + Double(index)
            item.source.validFrom = start
            item.source.validTo = start.addingTimeInterval(3600)
            return item
        }
        state.hourly = .available(fullHourly, baseValidation)

        let snapshot = try XCTUnwrap(WidgetWeatherSnapshot(state: state, asOf: now))
        XCTAssertEqual(snapshot.hours.count, WidgetWeatherSnapshot.maximumStoredHours)
        XCTAssertEqual(snapshot.hours.first?.date, now.addingTimeInterval(3600))
        XCTAssertEqual(snapshot.hours.first?.temperature, 51)
        XCTAssertEqual(snapshot.hours.last?.date, now.addingTimeInterval(24 * 3600))
        XCTAssertEqual(snapshot.hours.last?.temperature, 74)
        XCTAssertNotNil(snapshot.hourlyStamp)
    }

    func testMergingShiftedHourlySnapshotsRespects24HourCap() throws {
        let baseTime = now
        var firstState = fixtureState(validatedAt: baseTime)
        let firstValidation = try XCTUnwrap(firstState.hourly.validation)
        let template = try XCTUnwrap(firstState.hourly.value?.first)
        firstState.hourly = .available((1...24).map { index in
            var item = template
            item.date = baseTime.addingTimeInterval(Double(index) * 3600)
            item.temperature = 60 + Double(index)
            item.source.validTo = item.date.addingTimeInterval(3600)
            return item
        }, firstValidation)

        let laterTime = baseTime.addingTimeInterval(30 * 60)
        var secondState = fixtureState(validatedAt: laterTime)
        let secondValidation = try XCTUnwrap(secondState.hourly.validation)
        secondState.hourly = .available((1...24).map { index in
            var item = template
            item.date = laterTime.addingTimeInterval(Double(index) * 3600)
            item.temperature = 70 + Double(index)
            item.source.issuedAt = laterTime
            item.source.validatedAt = laterTime
            item.source.validTo = item.date.addingTimeInterval(3600)
            return item
        }, secondValidation)

        let first = try XCTUnwrap(WidgetWeatherSnapshot(state: firstState, asOf: baseTime))
        let second = try XCTUnwrap(WidgetWeatherSnapshot(state: secondState, asOf: laterTime))
        let merged = first.merging(second, at: laterTime)

        XCTAssertEqual(merged.hours.count, WidgetWeatherSnapshot.maximumStoredHours)
        XCTAssertEqual(merged.hours.map(\.date), merged.hours.map(\.date).sorted())
    }

    func testPartialForecastRefreshPreservesValidCachedCurrentAndPersistsCleanly() throws {
        let suite = "WidgetWeatherSnapshotTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SharedWeatherSettings(defaults: defaults)
        settings.homePlace = fixtureLocation

        let initial = try XCTUnwrap(WidgetWeatherSnapshot(state: fixtureState(validatedAt: now), asOf: now))
        settings.widgetExtensionSnapshot = initial

        let refreshTime = now.addingTimeInterval(10 * 60)
        var forecastOnly = fixtureState(validatedAt: refreshTime)
        forecastOnly.current = .unavailable("Station observation timed out")
        if case let .available(items, validation) = forecastOnly.daily {
            var day = items[0]
            day.daytimeHigh = 84
            day.overnightLow = 58
            forecastOnly.daily = .available([day], validation)
        }
        let fresh = try XCTUnwrap(WidgetWeatherSnapshot(state: forecastOnly, asOf: refreshTime))
        let storedPrevious = try XCTUnwrap(settings.widgetExtensionSnapshot)
        settings.widgetExtensionSnapshot = storedPrevious.merging(fresh, at: refreshTime)

        let combined = try XCTUnwrap(settings.displayableWidgetSnapshot(at: refreshTime))
        XCTAssertEqual(combined.temperature, initial.temperature)
        XCTAssertEqual(combined.condition, initial.condition)
        XCTAssertEqual(combined.currentProvider, initial.currentProvider)
        XCTAssertEqual(combined.currentStamp?.validatedAt, now)
        XCTAssertEqual(combined.high, 84)
        XCTAssertEqual(combined.low, 58)
        XCTAssertEqual(combined.highStamp?.validatedAt, refreshTime)
        XCTAssertEqual(combined.lowStamp?.validatedAt, refreshTime)
        XCTAssertEqual(combined.hours.count, 3)
        XCTAssertEqual(combined.hourlyStamp?.validatedAt, refreshTime)
    }

    private func fixtureState(validatedAt: Date? = nil) -> WeatherScreenState {
        let date = validatedAt ?? now
        var weather = MockWeather.snapshot
        weather.fetchedAt = date
        weather.location = fixtureLocation
        weather.current.source.provider = .nwsObservation
        weather.current.source.observedAt = date
        weather.current.source.expiresAt = date.addingTimeInterval(90 * 60)
        weather.current.source.validatedAt = date
        weather.hourly = Array(weather.hourly.prefix(3)).enumerated().map { index, item in
            var item = item
            item.date = now.addingTimeInterval(Double(index + 1) * 3600)
            item.source.provider = .nwsForecast
            item.source.issuedAt = date
            item.source.validTo = item.date.addingTimeInterval(3600)
            item.source.validatedAt = date
            return item
        }
        weather.daily = Array(weather.daily.prefix(1)).map { item in
            var item = item
            item.date = now
            item.source.provider = .nwsForecast
            item.source.issuedAt = date
            item.source.validTo = now.addingTimeInterval(10 * 3600)
            item.source.validatedAt = date
            return item
        }
        var state = WeatherScreenState(preview: weather)
        state.timeZoneIdentifier = "UTC"
        return state
    }
}

private extension WeatherProductState where Value == CurrentConditions {
    mutating func valueForTestTemperature(_ temperature: Double) {
        guard case .available(var value, let validation) = self else { return }
        value.temperature = temperature
        self = .available(value, validation)
    }
}
