import XCTest
@testable import PlainSky

final class NWSMapperTests: XCTestCase {
    func testCurrentObservationMapsCanonicalValues() throws {
        let now = try XCTUnwrap(NWSParsing.date("2026-09-19T23:00:00Z"))
        let observation = NWSObservationResponse(
            properties: NWSObservationProperties(
                stationId: "KIND",
                stationName: "Indianapolis International Airport",
                timestamp: "2026-09-19T22:30:00Z",
                textDescription: "Partly Cloudy",
                temperature: qv("unit:degC", 20),
                dewpoint: qv("unit:degC", 10),
                windDirection: qv("unit:degree_(angle)", 225),
                windSpeed: qv("unit:m_s-1", 10),
                windGust: qv("unit:m_s-1", 15),
                barometricPressure: qv("unit:Pa", 101_325),
                visibility: qv("unit:m", 16_093.44),
                relativeHumidity: qv("unit:percent", 50),
                windChill: nil,
                heatIndex: qv("unit:degC", 21)
            )
        )

        let mapped = try XCTUnwrap(
            NWSMapper.currentConditions(
                station: NWSStationProperties(
                    stationIdentifier: "KIND",
                    name: "Indianapolis International Airport"
                ),
                observation: observation,
                fetchedAt: now,
                now: now
            )
        )

        XCTAssertEqual(mapped.temperature, 68, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(mapped.apparentTemperature), 69.8, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(mapped.dewPoint), 50, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(mapped.humidity), 0.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(mapped.windSpeed), 22.369, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(mapped.windGust), 33.554, accuracy: 0.01)
        XCTAssertEqual(mapped.windDirection, "SW")
        XCTAssertEqual(try XCTUnwrap(mapped.visibilityMiles), 10, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(mapped.pressureMillibars), 1_013.25, accuracy: 0.01)
        XCTAssertEqual(mapped.condition, .partlyCloudy)
        XCTAssertEqual(mapped.source.provider, .nwsObservation)
    }

    func testStaleObservationIsRejected() throws {
        let now = try XCTUnwrap(NWSParsing.date("2026-09-19T23:00:00Z"))
        let observation = NWSObservationResponse(
            properties: NWSObservationProperties(
                stationId: "KOLD",
                stationName: "Old Station",
                timestamp: "2026-09-19T20:00:00Z",
                textDescription: "Clear",
                temperature: qv("unit:degC", 20),
                dewpoint: nil,
                windDirection: nil,
                windSpeed: nil,
                windGust: nil,
                barometricPressure: nil,
                visibility: nil,
                relativeHumidity: nil,
                windChill: nil,
                heatIndex: nil
            )
        )

        XCTAssertNil(
            NWSMapper.currentConditions(
                station: NWSStationProperties(
                    stationIdentifier: "KOLD",
                    name: "Old Station"
                ),
                observation: observation,
                fetchedAt: now,
                now: now
            )
        )
    }

    func testHourlyForecastUsesProviderPeriodAndGridValues() throws {
        let fetchedAt = try XCTUnwrap(NWSParsing.date("2026-09-19T21:00:00Z"))
        let period = forecastPeriod(
            number: 1,
            name: "",
            start: "2026-09-19T18:00:00-04:00",
            end: "2026-09-19T19:00:00-04:00",
            isDaytime: true,
            temperature: .quantity(qv("wmoUnit:degC", 20)),
            temperatureUnit: nil,
            precipitation: qv("wmoUnit:percent", 30),
            dewpoint: qv("wmoUnit:degC", 10),
            humidity: qv("wmoUnit:percent", 50),
            windSpeed: .quantity(qv("wmoUnit:km_h-1", 16.09344)),
            windGust: nil,
            windDirection: "SW",
            shortForecast: "Partly Cloudy",
            detailedForecast: ""
        )

        let response = NWSForecastResponse(
            properties: NWSForecastProperties(
                updated: nil,
                generatedAt: "2026-09-19T21:00:00Z",
                updateTime: nil,
                periods: [period]
            )
        )

        let grid = NWSGridpointProperties(
            updateTime: "2026-09-19T21:00:00Z",
            validTimes: nil,
            apparentTemperature: series(
                "wmoUnit:degC",
                "2026-09-19T18:00:00-04:00/PT1H",
                22
            ),
            windSpeed: nil,
            windGust: series(
                "wmoUnit:km_h-1",
                "2026-09-19T18:00:00-04:00/PT1H",
                32.18688
            ),
            relativeHumidity: nil,
            dewpoint: nil
        )

        let item = try XCTUnwrap(
            NWSMapper.hourlyForecast(
                response: response,
                grid: grid,
                sourceName: "NWS IND forecast grid",
                fetchedAt: fetchedAt
            ).first
        )

        XCTAssertEqual(item.temperature, 68, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(item.apparentTemperature), 71.6, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(item.dewPoint), 50, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(item.humidity), 0.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(item.windSpeed), 10, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(item.windGust), 20, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(item.precipitationChance), 0.3, accuracy: 0.001)
        XCTAssertEqual(item.condition, .partlyCloudy)
    }

    func testEnrichHourlyPreservesIdentitySourceAndBaseFieldsWhileFillingGaps() throws {
        let fetchedAt = try XCTUnwrap(NWSParsing.date("2026-09-19T21:00:00Z"))
        let firstPeriod = forecastPeriod(
            number: 1,
            name: "",
            start: "2026-09-19T18:00:00-04:00",
            end: "2026-09-19T19:00:00-04:00",
            isDaytime: true,
            temperature: .quantity(qv("wmoUnit:degC", 20)),
            temperatureUnit: nil,
            precipitation: qv("wmoUnit:percent", 30),
            dewpoint: qv("wmoUnit:degC", 10),
            humidity: qv("wmoUnit:percent", 50),
            windSpeed: .quantity(qv("wmoUnit:km_h-1", 16.09344)),
            windGust: nil,
            windDirection: "SW",
            shortForecast: "Partly Cloudy",
            detailedForecast: ""
        )
        let secondPeriod = forecastPeriod(
            number: 2,
            name: "",
            start: "2026-09-19T19:00:00-04:00",
            end: "2026-09-19T20:00:00-04:00",
            isDaytime: false,
            temperature: .quantity(qv("wmoUnit:degC", 18)),
            temperatureUnit: nil,
            precipitation: qv("wmoUnit:percent", 10),
            dewpoint: nil,
            humidity: nil,
            windSpeed: nil,
            windGust: nil,
            windDirection: "W",
            shortForecast: "Clear",
            detailedForecast: ""
        )
        let response = NWSForecastResponse(
            properties: NWSForecastProperties(
                updated: nil,
                generatedAt: "2026-09-19T21:00:00Z",
                updateTime: nil,
                periods: [firstPeriod, secondPeriod]
            )
        )
        let base = NWSMapper.hourlyForecast(
            response: response,
            grid: nil,
            sourceName: "NWS IND forecast grid",
            fetchedAt: fetchedAt
        )
        XCTAssertEqual(base.count, 2)
        XCTAssertNil(base[0].apparentTemperature)
        XCTAssertNil(base[1].humidity)

        let grid = NWSGridpointProperties(
            updateTime: "2026-09-19T21:00:00Z",
            validTimes: nil,
            apparentTemperature: NWSGridValueSeries(
                uom: "wmoUnit:degC",
                values: [
                    NWSGridValue(validTime: "2026-09-19T18:00:00-04:00/PT1H", value: 22),
                    NWSGridValue(validTime: "2026-09-19T19:00:00-04:00/PT1H", value: 19)
                ]
            ),
            windSpeed: NWSGridValueSeries(
                uom: "wmoUnit:km_h-1",
                values: [
                    NWSGridValue(validTime: "2026-09-19T18:00:00-04:00/PT1H", value: 48.28032),
                    NWSGridValue(validTime: "2026-09-19T19:00:00-04:00/PT1H", value: 16.09344)
                ]
            ),
            windGust: NWSGridValueSeries(
                uom: "wmoUnit:km_h-1",
                values: [
                    NWSGridValue(validTime: "2026-09-19T18:00:00-04:00/PT1H", value: 32.18688),
                    NWSGridValue(validTime: "2026-09-19T19:00:00-04:00/PT1H", value: 24.14016)
                ]
            ),
            relativeHumidity: NWSGridValueSeries(
                uom: "wmoUnit:percent",
                values: [
                    NWSGridValue(validTime: "2026-09-19T18:00:00-04:00/PT1H", value: 90),
                    NWSGridValue(validTime: "2026-09-19T19:00:00-04:00/PT1H", value: 65)
                ]
            ),
            dewpoint: NWSGridValueSeries(
                uom: "wmoUnit:degC",
                values: [
                    NWSGridValue(validTime: "2026-09-19T18:00:00-04:00/PT1H", value: 20),
                    NWSGridValue(validTime: "2026-09-19T19:00:00-04:00/PT1H", value: 12)
                ]
            )
        )

        let enriched = NWSMapper.enrichHourly(base, with: grid)

        XCTAssertEqual(enriched.map(\.id), base.map(\.id))
        XCTAssertEqual(enriched.map(\.source), base.map(\.source))

        // First hour keeps period values and fills only missing grid values.
        XCTAssertEqual(try XCTUnwrap(enriched[0].apparentTemperature), 71.6, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(enriched[0].humidity), 0.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(enriched[0].dewPoint), 50, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(enriched[0].windSpeed), 10, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(enriched[0].windGust), 20, accuracy: 0.01)

        // Second hour fills all missing fields from the grid series.
        XCTAssertEqual(try XCTUnwrap(enriched[1].apparentTemperature), 66.2, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(enriched[1].humidity), 0.65, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(enriched[1].dewPoint), 53.6, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(enriched[1].windSpeed), 10, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(enriched[1].windGust), 15, accuracy: 0.01)
    }

    func testDailyForecastKeepsTonightOnlyDayWithoutInventingHigh() throws {
        let fetchedAt = try XCTUnwrap(NWSParsing.date("2026-09-19T22:00:00Z"))

        let tonight = forecastPeriod(
            number: 1,
            name: "Tonight",
            start: "2026-09-19T18:00:00-04:00",
            end: "2026-09-20T06:00:00-04:00",
            isDaytime: false,
            temperature: .number(61),
            temperatureUnit: "F",
            precipitation: qv("wmoUnit:percent", 20),
            dewpoint: nil,
            humidity: nil,
            windSpeed: .text("5 mph"),
            windGust: nil,
            windDirection: "SW",
            shortForecast: "Partly Cloudy",
            detailedForecast: "Partly cloudy overnight."
        )

        let tomorrow = forecastPeriod(
            number: 2,
            name: "Sunday",
            start: "2026-09-20T06:00:00-04:00",
            end: "2026-09-20T18:00:00-04:00",
            isDaytime: true,
            temperature: .number(79),
            temperatureUnit: "F",
            precipitation: qv("wmoUnit:percent", 10),
            dewpoint: nil,
            humidity: nil,
            windSpeed: .text("7 mph"),
            windGust: nil,
            windDirection: "W",
            shortForecast: "Mostly Sunny",
            detailedForecast: "Mostly sunny."
        )

        let tomorrowNight = forecastPeriod(
            number: 3,
            name: "Sunday Night",
            start: "2026-09-20T18:00:00-04:00",
            end: "2026-09-21T06:00:00-04:00",
            isDaytime: false,
            temperature: .number(62),
            temperatureUnit: "F",
            precipitation: qv("wmoUnit:percent", 15),
            dewpoint: nil,
            humidity: nil,
            windSpeed: .text("4 mph"),
            windGust: nil,
            windDirection: "W",
            shortForecast: "Mostly Clear",
            detailedForecast: "Mostly clear."
        )

        let response = NWSForecastResponse(
            properties: NWSForecastProperties(
                updated: nil,
                generatedAt: "2026-09-19T22:00:00Z",
                updateTime: nil,
                periods: [tonight, tomorrow, tomorrowNight]
            )
        )

        let days = NWSMapper.dailyForecast(
            response: response,
            timeZoneIdentifier: "America/Indiana/Indianapolis",
            sourceName: "NWS IND forecast grid",
            fetchedAt: fetchedAt
        )

        XCTAssertEqual(days.count, 2)
        XCTAssertNil(days[0].daytimeHigh)
        XCTAssertEqual(days[0].overnightLow, 61)
        XCTAssertEqual(days[0].nighttimePrecipitationChance, 0.2)
        XCTAssertEqual(days[0].nighttimeCondition, .partlyCloudy)
        XCTAssertEqual(days[0].nighttimeWindDescription, "SW 5 mph")
        XCTAssertEqual(days[1].daytimeHigh, 79)
        XCTAssertEqual(days[1].overnightLow, 62)
        XCTAssertEqual(days[1].windDescription, "W 7 mph")
        XCTAssertEqual(days[1].nighttimeWindDescription, "W 4 mph")
        XCTAssertEqual(days[1].nighttimeCondition, .mostlyClear)
    }

    func testAlertsPreserveOfficialTextAndSortBySeverity() throws {
        let fetchedAt = try XCTUnwrap(NWSParsing.date("2026-09-19T22:00:00Z"))
        let collection = NWSAlertCollection(
            features: [
                alertFeature(id: "minor", event: "Flood Advisory", severity: "Minor"),
                alertFeature(id: "severe", event: "Tornado Warning", severity: "Severe")
            ]
        )

        let alerts = NWSMapper.alerts(
            collection: collection,
            fetchedAt: fetchedAt
        )

        XCTAssertEqual(alerts.map(\.id), ["severe", "minor"])
        XCTAssertEqual(alerts[0].description, "Official description.")
        XCTAssertEqual(alerts[0].instructions, "Official instructions.")
        XCTAssertEqual(alerts[0].severity, .severe)
    }

    func testAlertPrefersForecasterHeadlineAndKeepsAreas() throws {
        let fetchedAt = try XCTUnwrap(NWSParsing.date("2026-10-12T05:00:00Z"))
        let properties = NWSAlertProperties(
            event: "Special Weather Statement",
            headline: "Special Weather Statement issued October 12 at 12:46AM EDT by NWS Indianapolis IN",
            description: "If traveling through these areas this morning, be prepared for\nfog that could suddenly reduce visibilities to 1/4 mile or less.\n\nSlow down and allow\nextra time.",
            instruction: nil,
            severity: "Moderate",
            sent: "2026-10-12T04:46:00Z",
            effective: "2026-10-12T04:46:00Z",
            expires: "2026-10-12T12:00:00Z",
            senderName: "NWS Indianapolis IN",
            areaDesc: "Carroll; Warren; Tippecanoe",
            parameters: NWSAlertParameters(NWSheadline: ["AREAS OF FOG, LOCALLY DENSE THROUGH DAYBREAK"])
        )

        let alerts = NWSMapper.alerts(
            collection: NWSAlertCollection(features: [NWSAlertFeature(id: "sps", properties: properties)]),
            fetchedAt: fetchedAt
        )

        XCTAssertEqual(alerts[0].headline, "AREAS OF FOG, LOCALLY DENSE THROUGH DAYBREAK")
        XCTAssertEqual(alerts[0].areas, "Carroll; Warren; Tippecanoe")
        XCTAssertEqual(
            alerts[0].description,
            "If traveling through these areas this morning, be prepared for fog that could suddenly reduce visibilities to 1/4 mile or less.\n\nSlow down and allow extra time."
        )
    }

    func testAlertFallsBackToNWSHeadlineWithoutForecasterSummary() throws {
        let fetchedAt = try XCTUnwrap(NWSParsing.date("2026-09-19T22:00:00Z"))
        let alerts = NWSMapper.alerts(
            collection: NWSAlertCollection(features: [
                alertFeature(id: "tor", event: "Tornado Warning", severity: "Extreme")
            ]),
            fetchedAt: fetchedAt
        )

        XCTAssertEqual(alerts[0].headline, "Tornado Warning headline")
        XCTAssertNil(alerts[0].areas)
    }

    func testDecodesHeadlineParameterAndAreaFromNWSPayload() throws {
        let json = Data("""
        {"features":[{"id":"x","properties":{
          "event":"Special Weather Statement",
          "headline":"Special Weather Statement issued October 12 at 12:46AM EDT by NWS Indianapolis IN",
          "description":"Fog.","instruction":null,"severity":"Moderate",
          "effective":"2026-10-12T00:46:00-04:00","areaDesc":"Carroll; Warren",
          "parameters":{"AWIPSidentifier":["SPSIND"],"NWSheadline":["AREAS OF FOG"]}
        }}]}
        """.utf8)

        let collection = try JSONDecoder().decode(NWSAlertCollection.self, from: json)

        XCTAssertEqual(collection.features[0].properties.parameters?.NWSheadline, ["AREAS OF FOG"])
        XCTAssertEqual(collection.features[0].properties.areaDesc, "Carroll; Warren")
    }

    private func qv(_ unit: String, _ value: Double?) -> NWSQuantitativeValue {
        NWSQuantitativeValue(unitCode: unit, value: value)
    }

    private func series(
        _ unit: String,
        _ validTime: String,
        _ value: Double
    ) -> NWSGridValueSeries {
        NWSGridValueSeries(
            uom: unit,
            values: [
                NWSGridValue(validTime: validTime, value: value)
            ]
        )
    }

    private func forecastPeriod(
        number: Int,
        name: String,
        start: String,
        end: String,
        isDaytime: Bool,
        temperature: NWSForecastMeasurement?,
        temperatureUnit: String?,
        precipitation: NWSQuantitativeValue?,
        dewpoint: NWSQuantitativeValue?,
        humidity: NWSQuantitativeValue?,
        windSpeed: NWSForecastMeasurement?,
        windGust: NWSForecastMeasurement?,
        windDirection: String?,
        shortForecast: String?,
        detailedForecast: String?
    ) -> NWSForecastPeriod {
        NWSForecastPeriod(
            number: number,
            name: name,
            startTime: start,
            endTime: end,
            isDaytime: isDaytime,
            temperature: temperature,
            temperatureUnit: temperatureUnit,
            probabilityOfPrecipitation: precipitation,
            dewpoint: dewpoint,
            relativeHumidity: humidity,
            windSpeed: windSpeed,
            windGust: windGust,
            windDirection: windDirection,
            shortForecast: shortForecast,
            detailedForecast: detailedForecast
        )
    }

    private func alertFeature(
        id: String,
        event: String,
        severity: String
    ) -> NWSAlertFeature {
        NWSAlertFeature(
            id: id,
            properties: NWSAlertProperties(
                event: event,
                headline: "\(event) headline",
                description: "Official description.",
                instruction: "Official instructions.",
                severity: severity,
                sent: "2026-09-19T21:55:00Z",
                effective: "2026-09-19T22:00:00Z",
                expires: "2026-09-20T00:00:00Z",
                senderName: "NWS Indianapolis IN"
            )
        )
    }
}
