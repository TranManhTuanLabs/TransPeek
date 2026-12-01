import XCTest
@testable import TransPeek

/// Tests for `WPMDriver` (SwiftRead direction, step 2b-2): the WPM
/// timer driver steps the player cursor one unit at a time — a slide
/// (Style 1) or a line (Style 2) — and reports the first token of
/// each new unit. The timer really runs (short delays: WPM 2000),
/// so the advance tests are async.
@MainActor
final class WPMDriverTests: XCTestCase {
    /// Six words, chunk 2 → slides start at [0, 2, 4].
    private func slideEngineAndMap() -> (RSVPEngine, TokenIndexMap) {
        let text = "one two three four five six"
        return (
            RSVPEngine(text: text, wpm: 2000, chunkSize: 2),
            TokenIndexMap(text: text, wpm: 2000, chunkSize: 2)
        )
    }

    /// Three lines of 3 words → line starts at [0, 3, 6].
    private func lineEngineAndMap() -> (RSVPEngine, TokenIndexMap) {
        let text = "one two three\nfour five six\nseven eight nine"
        return (
            RSVPEngine(text: text, wpm: 2000, chunkSize: 1),
            TokenIndexMap(text: text, wpm: 2000, chunkSize: 1)
        )
    }

    func testSlideDriverAdvancesToNextSlideStart() async throws {
        let (engine, map) = slideEngineAndMap()
        let driver = WPMDriver(engine: engine, map: map, unit: .slide)
        let player = WordPlayer(map: map)
        let advanced = expectation(description: "advance to slide 2")
        var seen: [Int] = []
        player.onTokenIndexChanged = { token in
            seen.append(token)
            if token == 2 { advanced.fulfill() }
        }
        player.play(with: driver)
        try await fulfillment(of: [advanced], timeout: 5)
        XCTAssertEqual(player.currentTokenIdx, 2)
        XCTAssertEqual(seen.first, 2)
        driver.stop()
    }

    func testSlideDriverPlayFromStartsInMiddleSlide() async throws {
        let (engine, map) = slideEngineAndMap()
        let driver = WPMDriver(engine: engine, map: map, unit: .slide)
        let player = WordPlayer(map: map)
        let advanced = expectation(description: "advance to slide 3")
        player.onTokenIndexChanged = { token in
            if token == 4 { advanced.fulfill() }
        }
        // Token 3 lives in slide 2 (tokens 2–3), so the first
        // advance lands on slide 3's first token (4).
        player.play(with: driver, from: 3)
        try await fulfillment(of: [advanced], timeout: 5)
        XCTAssertEqual(player.currentTokenIdx, 4)
        driver.stop()
    }

    func testLineDriverAdvancesToNextLineStart() async throws {
        let (engine, map) = lineEngineAndMap()
        let driver = WPMDriver(engine: engine, map: map, unit: .line)
        let player = WordPlayer(map: map)
        let advanced = expectation(description: "advance to line 2")
        player.onTokenIndexChanged = { token in
            if token == 3 { advanced.fulfill() }
        }
        player.play(with: driver)
        try await fulfillment(of: [advanced], timeout: 5)
        XCTAssertEqual(player.currentTokenIdx, 3)
        driver.stop()
    }

    func testPauseKeepsUnit() async throws {
        let (engine, map) = slideEngineAndMap()
        let driver = WPMDriver(engine: engine, map: map, unit: .slide)
        let player = WordPlayer(map: map)
        let advanced = expectation(description: "advance to slide 2")
        player.onTokenIndexChanged = { token in
            if token == 2 { advanced.fulfill() }
        }
        player.play(with: driver)
        try await fulfillment(of: [advanced], timeout: 5)
        player.pause()
        // Longer than one slide delay: no further advance may happen.
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(player.currentTokenIdx, 2)
        XCTAssertFalse(player.isPlaying)
        driver.stop()
    }

    func testPlayAtLastUnitDoesNotPlay() {
        let (engine, map) = slideEngineAndMap()
        let driver = WPMDriver(engine: engine, map: map, unit: .slide)
        let player = WordPlayer(map: map)
        // Token 5 lives in the last slide (tokens 4–5): nothing
        // left to advance to, so the driver must not start.
        player.play(with: driver, from: 5)
        XCTAssertFalse(player.isPlaying)
        XCTAssertFalse(driver.isPlaying)
        XCTAssertEqual(player.currentTokenIdx, 5)
    }

    func testStopEndsDriver() async throws {
        let (engine, map) = slideEngineAndMap()
        let driver = WPMDriver(engine: engine, map: map, unit: .slide)
        let player = WordPlayer(map: map)
        let advanced = expectation(description: "advance to slide 2")
        player.onTokenIndexChanged = { token in
            if token == 2 { advanced.fulfill() }
        }
        player.play(with: driver)
        try await fulfillment(of: [advanced], timeout: 5)
        player.stop()
        XCTAssertFalse(player.isPlaying)
        XCTAssertFalse(driver.isPlaying)
        XCTAssertEqual(player.currentTokenIdx, 0)
    }
}
