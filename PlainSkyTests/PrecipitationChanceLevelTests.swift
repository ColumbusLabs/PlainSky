import XCTest
@testable import PlainSky

final class PrecipitationChanceLevelTests: XCTestCase {
    func testChanceLevelsMatchDisplayedPercentAtBoundaries() {
        XCTAssertNil(PrecipitationChanceLevel(chance: nil))
        XCTAssertNil(PrecipitationChanceLevel(chance: 0))
        XCTAssertNil(PrecipitationChanceLevel(chance: 0.004))
        XCTAssertEqual(PrecipitationChanceLevel(chance: 0.01), .low)
        XCTAssertEqual(PrecipitationChanceLevel(chance: 0.29), .low)
        XCTAssertEqual(PrecipitationChanceLevel(chance: 0.295), .medium)
        XCTAssertEqual(PrecipitationChanceLevel(chance: 0.59), .medium)
        XCTAssertEqual(PrecipitationChanceLevel(chance: 0.60), .high)
        XCTAssertEqual(PrecipitationChanceLevel(chance: 0.66), .high)
        XCTAssertEqual(PrecipitationChanceLevel(chance: 1), .high)
    }

    func testPreviewContainsAdjacentRainPeriodsAtDifferentLikelihoods() {
        let hours = MockWeather.snapshot.hourly
        XCTAssertEqual(hours[2].condition, .rain)
        XCTAssertEqual(hours[3].condition, .rain)
        XCTAssertEqual(hours[2].precipitationChance, 0.29)
        XCTAssertEqual(hours[3].precipitationChance, 0.66)
        XCTAssertNotEqual(
            PrecipitationChanceLevel(chance: hours[2].precipitationChance),
            PrecipitationChanceLevel(chance: hours[3].precipitationChance)
        )
    }
}
