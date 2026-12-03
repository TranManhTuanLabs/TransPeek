import SwiftUI
import XCTest

@testable import TransPeek

/// Tests for the default `speakSegmentsWithWordTracking` (auto-switch
/// Layer 2, step 2): the default speaks each segment in turn, in
/// order, with the right text/language, and forwards each word's
/// range with its segment index. The Apple override (real
/// synthesizer, all utterances queued upfront) cannot be unit-tested
/// without audio — its behaviour is verified by a live listen test.
@MainActor
final class TTSProviderSegmentsTests: XCTestCase {
    /// Fake provider: records each `speakWithWordTracking` call and
    /// reports one canned word range per segment, so the test can
    /// check the order and the segment indices.
    private final class FakeTTSProvider: TTSProvider, @unchecked Sendable {
        let id = "fake"
        let displayName = "Fake"
        let iconSystemName = "speaker"
        let isAvailable = true
        var isConfigured: Bool { true }

        var spoken: [(text: String, language: String, rate: Float)] = []
        var stopped = false

        func speak(_ text: String, language: String, accent: TTSAccent, rate: Float) async throws {
            spoken.append((text: text, language: language, rate: rate))
        }

        func speakWithWordTracking(
            _ text: String,
            language: String,
            accent: TTSAccent,
            rate: Float,
            onWordRange: @escaping @MainActor (NSRange) -> Void
        ) async throws {
            spoken.append((text: text, language: language, rate: rate))
            // One canned word range per segment (the first word).
            onWordRange(NSRange(location: 0, length: 1))
        }

        func stop() { stopped = true }

        func makeSettingsView() -> AnyView { AnyView(EmptyView()) }
    }

    func testDefaultSpeaksEachSegmentInOrder() async throws {
        let fake = FakeTTSProvider()
        var reported: [(index: Int, range: NSRange)] = []
        try await fake.speakSegmentsWithWordTracking(
            [
                TTSSpeechSegment(text: "Hello world.", language: "en", rate: 1.0),
                TTSSpeechSegment(text: "Xin chào.", language: "vi", rate: 0.8),
            ],
            accent: .american
        ) { index, range in
            reported.append((index: index, range: range))
        }
        XCTAssertEqual(fake.spoken.count, 2)
        XCTAssertEqual(fake.spoken[0].text, "Hello world.")
        XCTAssertEqual(fake.spoken[0].language, "en")
        XCTAssertEqual(fake.spoken[0].rate, 1.0)
        XCTAssertEqual(fake.spoken[1].text, "Xin chào.")
        XCTAssertEqual(fake.spoken[1].language, "vi")
        // Each segment keeps its own language's rate.
        XCTAssertEqual(fake.spoken[1].rate, 0.8)
        XCTAssertEqual(reported.count, 2)
        XCTAssertEqual(reported[0].index, 0)
        XCTAssertEqual(reported[1].index, 1)
    }

    func testDefaultWithNoSegmentsSpeaksNothing() async throws {
        let fake = FakeTTSProvider()
        var reported: [(index: Int, range: NSRange)] = []
        try await fake.speakSegmentsWithWordTracking([], accent: .american) { index, range in
            reported.append((index: index, range: range))
        }
        XCTAssertTrue(fake.spoken.isEmpty)
        XCTAssertTrue(reported.isEmpty)
    }
}
