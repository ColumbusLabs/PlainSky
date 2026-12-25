import XCTest
@testable import PlainSky

@MainActor
final class RadarPlaybackStateTests: XCTestCase {
    func testReplaceFramesSortsAndSelectsNewest() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/ows"))
        let base = Date(timeIntervalSince1970: 1_000)

        let state = RadarPlaybackState()
        state.replaceFrames([
            RadarFrame(id: "later", timestamp: base.addingTimeInterval(120), serviceURL: url, layerName: "radar"),
            RadarFrame(id: "earlier", timestamp: base, serviceURL: url, layerName: "radar")
        ])

        XCTAssertEqual(state.frames.map(\.id), ["earlier", "later"])
        XCTAssertEqual(state.selectedFrame?.id, "later")
        XCTAssertEqual(state.selectedIndex, 1)
    }

    func testAdvanceWrapsAcrossAvailableFrames() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/ows"))
        let base = Date(timeIntervalSince1970: 1_000)

        let state = RadarPlaybackState()
        state.replaceFrames([
            RadarFrame(id: "one", timestamp: base, serviceURL: url, layerName: "radar"),
            RadarFrame(id: "two", timestamp: base.addingTimeInterval(60), serviceURL: url, layerName: "radar")
        ])

        state.advance()
        XCTAssertEqual(state.selectedFrame?.id, "one")

        state.advance()
        XCTAssertEqual(state.selectedFrame?.id, "two")
    }

    func testPlaybackCannotStartWithFewerThanTwoFrames() {
        let state = RadarPlaybackState()
        state.togglePlayback()
        XCTAssertFalse(state.isPlaying)
    }

    func testReplaceFramesSelectsLatestObservedWhenForecastPresentAndResetsOnEmpty() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com/ows"))
        let base = Date(timeIntervalSince1970: 1_000)

        let state = RadarPlaybackState()
        state.prefetchProgress = 0.75
        state.readyFrameIDs = ["obs-1"]

        state.replaceFrames([
            RadarFrame(id: "obs-1", timestamp: base, serviceURL: url, layerName: "radar", kind: .observed),
            RadarFrame(id: "obs-2", timestamp: base.addingTimeInterval(120), serviceURL: url, layerName: "radar", kind: .observed),
            RadarFrame(id: "fcst-1", timestamp: base.addingTimeInterval(900), serviceURL: url, layerName: "hrrr", kind: .forecast)
        ])

        XCTAssertEqual(state.latestObservedIndex, 1)
        XCTAssertEqual(state.firstForecastIndex, 2)
        XCTAssertEqual(state.selectedIndex, 1)
        XCTAssertEqual(state.selectedFrame?.id, "obs-2")

        state.replaceFrames([])
        XCTAssertTrue(state.frames.isEmpty)
        XCTAssertTrue(state.readyFrameIDs.isEmpty)
        XCTAssertEqual(state.prefetchProgress, 0)
    }
}
