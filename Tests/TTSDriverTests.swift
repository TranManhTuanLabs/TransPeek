import Foundation
import XCTest

@testable import TransPeek

/// Tests for `TTSDriver` (step 2c, rewired for auto-switch Layer 2
/// step 3). The speech call is injected as a fake, so no real audio
/// is spoken: the fake records the segments, reports canned word
/// ranges with their segment index, and returns true (finished on
/// its own). The real coordinator is only there because the driver
/// holds one — its `stop()` is a no-op here.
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

    // MARK: - Segments + mapping (no speech)

    func testSegmentsFromFirstTokenIsWholeText() {
        let driver = makeDriver()
        let segments = driver.languageSegments(from: 0)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual((map.text as NSString).substring(with: segments[0].range), "Hello world, this is a test.")
        XCTAssertEqual(segments[0].language, "en")
    }

    func testSegmentsFromMiddleTokenStartsAtThatWord() {
        let driver = makeDriver()
        let segments = driver.languageSegments(from: 2)
        XCTAssertEqual(segments.count, 1)
        // Token 2 is "this" — the segment starts exactly there.
        XCTAssertEqual((map.text as NSString).substring(with: segments[0].range), "this is a test.")
        XCTAssertEqual(segments[0].language, "en")
    }

    func testSegmentsFromLastToken() {
        let driver = makeDriver()
        let segments = driver.languageSegments(from: 5)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual((map.text as NSString).substring(with: segments[0].range), "test.")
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

    func testEmptyMapSegmentsAreEmpty() {
        let empty = TokenIndexMap(text: "", wpm: 500, chunkSize: 6)
        let driver = TTSDriver(coordinator: coordinator, map: empty, language: "en")
        XCTAssertTrue(driver.languageSegments(from: 0).isEmpty)
    }

    func testMixedTextSegmentsSwitchLanguage() {
        // Deterministic detector (per word): "vi" for a word
        // holding a Vietnamese diacritic or "Xin", else "en" (same
        // fake as LanguageSegmenterTests). "kiểm thử" (not "kiểm
        // tra") so every Vietnamese word carries a diacritic.
        let mixed = TokenIndexMap(text: "Hello world, this is a test. Xin chào thế giới, đây là một bài kiểm thử.", wpm: 500, chunkSize: 6)
        let driver = TTSDriver(coordinator: coordinator, map: mixed, language: "en", detect: fakeDetect)
        let segments = driver.languageSegments(from: 0)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual((mixed.text as NSString).substring(with: segments[0].range), "Hello world, this is a test.")
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual((mixed.text as NSString).substring(with: segments[1].range), "Xin chào thế giới, đây là một bài kiểm thử.")
    }

    func testCandidateLanguagesGateDriverSegments() {
        // Keep one voice when Vietnamese is outside the candidates.
        let mixed = TokenIndexMap(text: "Hello world. Xin chào thế giới.", wpm: 500, chunkSize: 6)
        let gated = TTSDriver(
            coordinator: coordinator,
            map: mixed,
            language: "en",
            detect: fakeDetect,
            candidateLanguages: ["en"]
        )
        let allowed = TTSDriver(
            coordinator: coordinator,
            map: mixed,
            language: "en",
            detect: fakeDetect,
            candidateLanguages: ["en", "vi"]
        )
        XCTAssertEqual(gated.languageSegments(from: 0).map(\.language), ["en"])
        XCTAssertEqual(allowed.languageSegments(from: 0).map(\.language), ["en", "vi"])
    }

    func testAutoSwitchOffKeepsOneVoice() {
        // OFF keeps the selected language for the whole mixed text.
        let mixed = TokenIndexMap(text: "Hello world. Xin chào thế giới.", wpm: 500, chunkSize: 6)
        let driver = TTSDriver(
            coordinator: coordinator,
            map: mixed,
            language: "vi",
            detect: fakeDetect,
            candidateLanguages: ["en", "vi"],
            autoSwitchEnabled: false
        )
        XCTAssertEqual(driver.languageSegments(from: 0).map(\.language), ["vi"])
    }

    // MARK: - Play / pause / stop (fake speech)

    func testPlaySpeaksFromCursorAndAdvances() async {
        // Fake: report the first word of the first segment
        // (location 0), then finish.
        let spoken = expectation(description: "fake speak called")
        var spokenText = ""
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { segments, onRange in
            spokenText = segments[0].text
            onRange(0, NSRange(location: 0, length: 5))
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
        // The read starts at token 2 ("this")...
        XCTAssertEqual(spokenText, "this is a test.")
        // ...and the first spoken word advances the player to token 2.
        XCTAssertEqual(advanced, [2])
        // The read finished: the driver stops playing.
        await fulfillment(of: [finished], timeout: 5)
        XCTAssertFalse(player.isPlaying)
    }

    func testPlayFromMiddleReportsMiddleToken() async {
        // Fake: report a word in the middle of the first segment
        // (location 5 = "is") — the player must land on token 3.
        let spoken = expectation(description: "fake speak called")
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { _, onRange in
            onRange(0, NSRange(location: 5, length: 2))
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

    func testPlayMixedTextAdvancesIntoSecondSegment() async {
        // Mixed text: segment 0 = "Hello world, this is a test."
        // (en, tokens 0-5), segment 1 = "Xin chào thế giới, đây là
        // một bài kiểm thử." (vi, tokens 6-15). Fake: report the
        // first word of segment 1 ("Xin", location 0 in that
        // segment) — the player must land on token 6.
        let mixed = TokenIndexMap(text: "Hello world, this is a test. Xin chào thế giới, đây là một bài kiểm thử.", wpm: 500, chunkSize: 6)
        let spoken = expectation(description: "fake speak called")
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { segments, onRange in
            XCTAssertEqual(segments.count, 2)
            XCTAssertEqual(segments[0].language, "en")
            XCTAssertEqual(segments[1].language, "vi")
            onRange(1, NSRange(location: 0, length: 3))
            spoken.fulfill()
            return true
        }
        let driver = TTSDriver(coordinator: coordinator, map: mixed, language: "en", speak: fake, detect: fakeDetect)
        let player = WordPlayer(map: mixed)
        var advanced: [Int] = []
        player.onTokenIndexChanged = { advanced.append($0) }
        player.play(with: driver, from: 0)
        await fulfillment(of: [spoken], timeout: 5)
        // `play(from: 0)` keeps the cursor at 0 (no notification —
        // no change), then "Xin" advances it to token 6.
        XCTAssertEqual(advanced, [6])
    }

    func testPauseKeepsCursor() async {
        // Fake: never finish (waits until cancelled) — the driver
        // keeps playing until pause() stops it.
        let started = expectation(description: "fake speak started")
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { _, onRange in
            onRange(0, NSRange(location: 0, length: 5))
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
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { _, onRange in
            onRange(0, NSRange(location: 0, length: 5))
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

    /// Deterministic detector for mixed-text tests (per word):
    /// "vi" for a word holding a Vietnamese diacritic or "Xin",
    /// else "en" (same fake as LanguageSegmenterTests).
    private func fakeDetect(_ word: String) -> DetectionResult {
        if word.contains("Xin") || word.contains(where: { !$0.isASCII }) {
            return DetectionResult(language: "vi", confidence: 0.9, isReliable: true)
        }
        return DetectionResult(language: "en", confidence: 0.9, isReliable: true)
    }
}
