import Foundation
import XCTest

@testable import TransPeek

/// Tests for `TTSDriver` (step 2c). The speech call is injected
/// as a fake, so no real audio is spoken: the fake records the
/// utterance text, reports canned word ranges, and returns true
/// (finished on its own). The real coordinator is only there
/// because the driver holds one — its `stop()` is a no-op here.
@MainActor
final class TTSDriverTests: XCTestCase {
    private var coordinator: TTSCoordinator!
    private var map: TokenIndexMap!

    override func setUp() {
        super.setUp()
        // A registry needs at least one provider (its init has a
        // precondition) — the built-in Apple provider. The tests
        // inject a fake speak, so it never actually speaks.
        coordinator = TTSCoordinator(registry: TTSProviderRegistry.builtIn())
        map = TokenIndexMap(text: "Hello world, this is a test.", wpm: 500, chunkSize: 6)
    }

    // MARK: - Utterance + mapping (no speech)

    func testUtteranceTextFromFirstTokenIsWholeText() {
        let driver = makeDriver()
        XCTAssertEqual(driver.utteranceText(from: 0), "Hello world, this is a test.")
    }

    func testUtteranceTextFromMiddleTokenStartsAtThatWord() {
        let driver = makeDriver()
        // Token 2 is "this" — the utterance starts exactly there.
        XCTAssertEqual(driver.utteranceText(from: 2), "this is a test.")
    }

    func testUtteranceTextFromLastToken() {
        let driver = makeDriver()
        XCTAssertEqual(driver.utteranceText(from: 5), "test.")
    }

    func testTokenIndexForUtteranceRange() {
        let driver = makeDriver()
        // The utterance starts at token 2 ("this", location 13).
        let base = map.tokens[2].range.location
        // Range at utterance location 0 = "this" -> token 2.
        XCTAssertEqual(driver.tokenIndex(forUtteranceRange: NSRange(location: 0, length: 4), baseLocation: base), 2)
        // Range inside "is" (utterance location 5) -> token 3.
        XCTAssertEqual(driver.tokenIndex(forUtteranceRange: NSRange(location: 5, length: 2), baseLocation: base), 3)
        // Range inside "test." (utterance location 11) -> token 5.
        XCTAssertEqual(driver.tokenIndex(forUtteranceRange: NSRange(location: 11, length: 4), baseLocation: base), 5)
    }

    func testEmptyMapUtteranceIsEmpty() {
        let empty = TokenIndexMap(text: "", wpm: 500, chunkSize: 6)
        let driver = TTSDriver(coordinator: coordinator, map: empty, language: "en")
        XCTAssertEqual(driver.utteranceText(from: 0), "")
    }

    // MARK: - Play / pause / stop (fake speech)

    func testPlaySpeaksFromCursorAndAdvances() async {
        // Fake: report the first word of the utterance (location 0),
        // then finish.
        let spoken = expectation(description: "fake speak called")
        var spokenText = ""
        let fake: @MainActor (String, String, @escaping @MainActor (NSRange) -> Void) async -> Bool = { text, _, onRange in
            spokenText = text
            onRange(NSRange(location: 0, length: 5))
            spoken.fulfill()
            return true
        }
        let driver = TTSDriver(coordinator: coordinator, map: map, language: "en", speak: fake)
        let player = WordPlayer(map: map)
        var advanced: [Int] = []
        player.onTokenIndexChanged = { advanced.append($0) }
        // Wait for the driver to finish on its own (not just for
        // the fake to start): only then has the player's
        // `isPlaying` flipped to false.
        let finished = expectation(description: "driver finished")
        player.onFinished = { finished.fulfill() }
        player.play(with: driver, from: 2)
        await fulfillment(of: [spoken], timeout: 5)
        // The utterance starts at token 2 ("this")...
        XCTAssertEqual(spokenText, "this is a test.")
        // ...and the first spoken word advances the player to token 2.
        XCTAssertEqual(advanced, [2])
        // The utterance finished: the driver stops playing.
        await fulfillment(of: [finished], timeout: 5)
        XCTAssertFalse(player.isPlaying)
    }

    func testPlayFromMiddleReportsMiddleToken() async {
        // Fake: report a word in the middle of the utterance
        // (location 5 = "is") — the player must land on token 3.
        let spoken = expectation(description: "fake speak called")
        let fake: @MainActor (String, String, @escaping @MainActor (NSRange) -> Void) async -> Bool = { _, _, onRange in
            onRange(NSRange(location: 5, length: 2))
            spoken.fulfill()
            return true
        }
        let driver = TTSDriver(coordinator: coordinator, map: map, language: "en", speak: fake)
        let player = WordPlayer(map: map)
        var advanced: [Int] = []
        player.onTokenIndexChanged = { advanced.append($0) }
        player.play(with: driver, from: 2)
        await fulfillment(of: [spoken], timeout: 5)
        // `play(from: 2)` moves the cursor 0 -> 2 (notifies [2]),
        // then the spoken word "is" advances it to token 3.
        XCTAssertEqual(advanced, [2, 3])
    }

    func testPauseKeepsCursor() async {
        // Fake: never finish (waits until cancelled) — the driver
        // keeps playing until pause() stops it.
        let started = expectation(description: "fake speak started")
        let fake: @MainActor (String, String, @escaping @MainActor (NSRange) -> Void) async -> Bool = { _, _, onRange in
            onRange(NSRange(location: 0, length: 5))
            started.fulfill()
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            return false
        }
        let driver = TTSDriver(coordinator: coordinator, map: map, language: "en", speak: fake)
        let player = WordPlayer(map: map)
        player.play(with: driver, from: 2)
        await fulfillment(of: [started], timeout: 5)
        XCTAssertTrue(player.isPlaying)
        XCTAssertEqual(player.currentTokenIdx, 2)
        player.pause()
        XCTAssertFalse(player.isPlaying)
        // Pause keeps the cursor — resume restarts from token 2.
        XCTAssertEqual(player.currentTokenIdx, 2)
    }

    func testStopResetsCursor() async {
        let started = expectation(description: "fake speak started")
        let fake: @MainActor (String, String, @escaping @MainActor (NSRange) -> Void) async -> Bool = { _, _, onRange in
            onRange(NSRange(location: 0, length: 5))
            started.fulfill()
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            return false
        }
        let driver = TTSDriver(coordinator: coordinator, map: map, language: "en", speak: fake)
        let player = WordPlayer(map: map)
        player.play(with: driver, from: 2)
        await fulfillment(of: [started], timeout: 5)
        player.stop()
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.currentTokenIdx, 0)
    }

    func testEmptyMapDoesNotPlay() {
        let empty = TokenIndexMap(text: "", wpm: 500, chunkSize: 6)
        let driver = TTSDriver(coordinator: coordinator, map: empty, language: "en")
        let player = WordPlayer(map: empty)
        player.play(with: driver)
        XCTAssertFalse(player.isPlaying)
    }

    // MARK: - Helpers

    private func makeDriver() -> TTSDriver {
        TTSDriver(coordinator: coordinator, map: map, language: "en")
    }
}
