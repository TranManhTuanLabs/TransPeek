import Foundation
import XCTest

@testable import TransPeek

/// Tests for `SpeechPlayer` speaking language segments (auto-switch
/// Layer 2 on the page — Manh 2026-12-02). The speech call is injected
/// as a fake, so no real audio is spoken: the fake records the
/// segments, reports canned word ranges with their segment index, and
/// returns true (finished on its own). The real coordinator is only
/// there because the player holds one — its `stop()` is a no-op here.
@MainActor
final class SpeechPlayerTests: XCTestCase {
    private var coordinator: TTSCoordinator!

    override func setUp() {
        super.setUp()
        // A registry needs at least one provider (its init has a
        // precondition) — the built-in Apple provider. The tests
        // inject a fake speak, so it never actually speaks.
        coordinator = TTSCoordinator(registry: TTSProviderRegistry.builtIn())
    }

    // MARK: - Segments (fake speech)

    func testSingleLanguageTextSpeaksOneSegment() async {
        let spoken = expectation(description: "fake speak called")
        var recorded: [TTSSpeechSegment] = []
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { segments, _ in
            recorded = segments
            spoken.fulfill()
            return true
        }
        let player = SpeechPlayer(ttsCoordinator: coordinator, speak: fake)
        let ended = expectation(description: "player ended")
        player.onEnded = { ended.fulfill() }
        player.play(text: "Hello world, this is a test.", language: "en")
        await fulfillment(of: [spoken, ended], timeout: 5)
        XCTAssertEqual(recorded.count, 1)
        XCTAssertEqual(recorded[0].text, "Hello world, this is a test.")
        XCTAssertEqual(recorded[0].language, "en")
        XCTAssertFalse(player.isActive)
    }

    func testMixedTextSpeaksTwoSegments() async {
        let mixed = "Hello world, this is a test. Xin chào thế giới, đây là một bài kiểm thử."
        let spoken = expectation(description: "fake speak called")
        var recorded: [TTSSpeechSegment] = []
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { segments, _ in
            recorded = segments
            spoken.fulfill()
            return true
        }
        let player = SpeechPlayer(ttsCoordinator: coordinator, speak: fake, detect: fakeDetect)
        player.play(text: mixed, language: "en")
        await fulfillment(of: [spoken], timeout: 5)
        XCTAssertEqual(recorded.count, 2)
        XCTAssertEqual(recorded[0].language, "en")
        XCTAssertEqual(recorded[0].text, "Hello world, this is a test.")
        XCTAssertEqual(recorded[1].language, "vi")
        XCTAssertEqual(recorded[1].text, "Xin chào thế giới, đây là một bài kiểm thử.")
    }

    func testWordRangeMapsToFullUnit() async {
        // Mixed text: segment 1 ("Xin...") starts at location 29 in
        // the unit. Fake: report "Xin" (location 0 in segment 1) —
        // the player must forward location 29.
        let mixed = "Hello world, this is a test. Xin chào thế giới."
        let reported = expectation(description: "word range reported")
        var forwarded: [NSRange] = []
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { _, onRange in
            onRange(1, NSRange(location: 0, length: 3))
            reported.fulfill()
            return true
        }
        let player = SpeechPlayer(ttsCoordinator: coordinator, speak: fake, detect: fakeDetect)
        player.onWordRange = { forwarded.append($0) }
        player.play(text: mixed, language: "en")
        await fulfillment(of: [reported], timeout: 5)
        XCTAssertEqual(forwarded, [NSRange(location: 29, length: 3)])
    }

    func testPauseThenResumeResegmentsFromStoppedWord() async {
        // Fake: report the word "this" (location 13), then wait until
        // cancelled — the player keeps playing until pause() stops it.
        // (pause() stops the coordinator, not the task, so the fake
        // keeps sleeping; resume() bumps the generation, so the stale
        // task is discarded when it wakes.)
        let started = expectation(description: "fake speak started")
        var calls = 0
        var secondCallText = ""
        let resumed = expectation(description: "second speak called")
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { segments, onRange in
            calls += 1
            if calls == 1 {
                onRange(0, NSRange(location: 13, length: 4))
                started.fulfill()
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                return false
            }
            secondCallText = segments[0].text
            resumed.fulfill()
            return true
        }
        let player = SpeechPlayer(ttsCoordinator: coordinator, speak: fake)
        player.play(text: "Hello world, this is a test.", language: "en")
        await fulfillment(of: [started], timeout: 5)
        XCTAssertEqual(player.state, .playing)
        player.pause()
        XCTAssertEqual(player.state, .paused)
        // Resume re-segments from the stopped word ("this", location
        // 13) — not from the start of the unit.
        player.resume()
        await fulfillment(of: [resumed], timeout: 5)
        XCTAssertEqual(secondCallText, "this is a test.")
    }

    func testEmptyTextEndsWithoutSpeaking() async {
        var calls = 0
        let fake: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool = { _, _ in
            calls += 1
            return true
        }
        let player = SpeechPlayer(ttsCoordinator: coordinator, speak: fake)
        let ended = expectation(description: "player ended")
        player.onEnded = { ended.fulfill() }
        player.play(text: "", language: "en")
        await fulfillment(of: [ended], timeout: 5)
        XCTAssertEqual(calls, 0)
        XCTAssertFalse(player.isActive)
    }

    // MARK: - Helpers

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
