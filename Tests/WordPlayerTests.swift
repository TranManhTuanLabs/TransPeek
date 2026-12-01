import XCTest
@testable import TransPeek

/// Tests for `WordPlayer` (SwiftRead direction, step 2a): the shared
/// word cursor + driver switcher, driven by a fake driver so the
/// player logic is verified before any real driver exists.
/// @MainActor (step 2b-1): the player + driver protocol are
/// @MainActor, so the tests run on the main actor too.
@MainActor
final class WordPlayerTests: XCTestCase {
    /// A stand-in driver: records what the player asked it to do
    /// and lets the test pretend the word advanced.
    @MainActor
    final class FakeDriver: WordPlayerDriver {
        var isPlaying = false
        var onAdvance: (@MainActor (Int) -> Void)?
        var onFinished: (@MainActor () -> Void)?
        var playedFrom: Int?
        var playCount = 0
        var pauseCount = 0
        var stopCount = 0

        func play(from tokenIndex: Int) {
            isPlaying = true
            playedFrom = tokenIndex
            playCount += 1
        }

        func pause() {
            isPlaying = false
            pauseCount += 1
        }

        func stop() {
            isPlaying = false
            stopCount += 1
        }

        /// Pretend this driver advanced the cursor to `index`.
        func emitAdvance(to index: Int) {
            onAdvance?(index)
        }
    }

    func testPlayStartsDriverFromCursor() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three"))
        let driver = FakeDriver()
        player.play(with: driver)
        XCTAssertTrue(player.isPlaying)
        XCTAssertEqual(driver.playedFrom, 0)
        XCTAssertEqual(driver.playCount, 1)
    }

    func testPlayFromMovesCursorFirst() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three four five"))
        let driver = FakeDriver()
        player.play(with: driver, from: 3)
        XCTAssertEqual(player.currentTokenIdx, 3)
        XCTAssertEqual(driver.playedFrom, 3)
    }

    func testAdvanceMovesCursorAndNotifies() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three four"))
        let driver = FakeDriver()
        var notified: [Int] = []
        player.onTokenIndexChanged = { notified.append($0) }
        player.play(with: driver)
        driver.emitAdvance(to: 2)
        XCTAssertEqual(player.currentTokenIdx, 2)
        XCTAssertEqual(notified, [2])
    }

    func testAdvanceClampsToMap() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three"))
        let driver = FakeDriver()
        player.play(with: driver)
        driver.emitAdvance(to: 99)
        XCTAssertEqual(player.currentTokenIdx, 2)
        driver.emitAdvance(to: -5)
        XCTAssertEqual(player.currentTokenIdx, 0)
    }

    func testAdvanceDoesNotNotifyWhenUnchanged() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three"))
        let driver = FakeDriver()
        var notified: [Int] = []
        player.onTokenIndexChanged = { notified.append($0) }
        player.play(with: driver)
        driver.emitAdvance(to: 0)
        XCTAssertTrue(notified.isEmpty)
    }

    func testPauseKeepsCursor() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three four"))
        let driver = FakeDriver()
        player.play(with: driver)
        driver.emitAdvance(to: 2)
        player.pause()
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.currentTokenIdx, 2)
        XCTAssertEqual(driver.pauseCount, 1)
    }

    func testResumeContinuesFromExactWord() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three four"))
        let driver = FakeDriver()
        player.play(with: driver)
        driver.emitAdvance(to: 2)
        player.pause()
        player.play(with: driver)
        // Resume is a fresh play from the kept cursor — not the
        // slide start (0).
        XCTAssertEqual(driver.playedFrom, 2)
        XCTAssertEqual(driver.playCount, 2)
    }

    func testSwitchingDriversKeepsCursor() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three four"))
        let first = FakeDriver()
        let second = FakeDriver()
        player.play(with: first)
        first.emitAdvance(to: 3)
        player.play(with: second)
        XCTAssertEqual(first.stopCount, 1)
        XCTAssertEqual(player.currentTokenIdx, 3)
        XCTAssertEqual(second.playedFrom, 3)
        // The old driver no longer moves the cursor.
        first.emitAdvance(to: 0)
        XCTAssertEqual(player.currentTokenIdx, 3)
    }

    func testStopResetsCursor() {
        let player = WordPlayer(map: TokenIndexMap(text: "one two three four"))
        let driver = FakeDriver()
        player.play(with: driver)
        driver.emitAdvance(to: 3)
        player.stop()
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.currentTokenIdx, 0)
        XCTAssertEqual(driver.stopCount, 1)
    }

    func testEmptyMapDoesNothing() {
        let player = WordPlayer(map: TokenIndexMap(text: "   "))
        let driver = FakeDriver()
        player.play(with: driver)
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(driver.playCount, 0)
        player.advance(to: 5)
        XCTAssertEqual(player.currentTokenIdx, 0)
    }
}
