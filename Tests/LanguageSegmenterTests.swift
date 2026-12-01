import XCTest

@testable import TransPeek

/// LanguageSegmenter tests (auto-switch Layer 2, step 1): the segment
/// rules — one segment per sentence run, same-language sentences
/// merge, a short/uncertain sentence keeps the previous voice, the
/// first sentence falls back when unreliable, and a resume starts
/// mid-sentence but detects on the whole sentence. The fake detector
/// drives the rules deterministically; one test uses the real
/// recognizer on clear EN/VI sentences.
final class LanguageSegmenterTests: XCTestCase {
    /// Fake detector: "vi" for sentences mentioning Xin, "en"
    /// otherwise. Reliable unless the sentence is just "OK."
    private func fakeDetect(_ text: String) -> DetectionResult {
        if text.trimmingCharacters(in: .whitespacesAndNewlines) == "OK." {
            return DetectionResult(language: nil, confidence: 0, isReliable: false)
        }
        if text.contains("Xin") || text.contains("chào") {
            return DetectionResult(language: "vi", confidence: 0.9, isReliable: true)
        }
        return DetectionResult(language: "en", confidence: 0.9, isReliable: true)
    }

    func testSingleLanguageTextIsOneSegment() {
        let map = TokenIndexMap(text: "Hello world. This is a test.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 5)
        XCTAssertEqual(segments[0].range.location, map.tokens[0].range.location)
        XCTAssertEqual(segments[0].range.upperBound, map.tokens[5].range.upperBound)
    }

    func testMixedEnglishVietnameseIsTwoSegments() {
        let map = TokenIndexMap(text: "Hello world. Xin chào thế giới.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 1)
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual(segments[1].firstTokenIndex, 2)
        XCTAssertEqual(segments[1].lastTokenIndex, 5)
    }

    func testUncertainSentenceKeepsPreviousLanguage() {
        let map = TokenIndexMap(text: "Hello world. OK. Xin chào.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        // "OK." is unreliable, so it stays English and merges with
        // the first segment; the Vietnamese sentence is its own.
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 2)
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual(segments[1].firstTokenIndex, 3)
        XCTAssertEqual(segments[1].lastTokenIndex, 4)
    }

    func testFirstSentenceUnreliableUsesFallback() {
        let map = TokenIndexMap(text: "OK. Xin chào.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 0)
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual(segments[1].firstTokenIndex, 1)
        XCTAssertEqual(segments[1].lastTokenIndex, 2)
    }

    func testEmptyTextHasNoSegments() {
        let empty = TokenIndexMap(text: "")
        XCTAssertTrue(LanguageSegmenter.segments(for: empty, fallbackLanguage: "en", detect: fakeDetect).isEmpty)
        let blank = TokenIndexMap(text: "   ")
        XCTAssertTrue(LanguageSegmenter.segments(for: blank, fallbackLanguage: "en", detect: fakeDetect).isEmpty)
    }

    func testResumeMidSentenceStartsAtCursorButDetectsWholeSentence() {
        let map = TokenIndexMap(text: "Hello world. This is a test. Xin chào.")
        // Resume at token 3 ("is", mid-sentence): the first segment
        // starts at token 3, but its language comes from the whole
        // sentence "This is a test." (English).
        let segments = LanguageSegmenter.segments(for: map, from: 3, fallbackLanguage: "en", detect: fakeDetect)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 3)
        XCTAssertEqual(segments[0].lastTokenIndex, 5)
        XCTAssertEqual(segments[0].range.location, map.tokens[3].range.location)
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual(segments[1].firstTokenIndex, 6)
        XCTAssertEqual(segments[1].lastTokenIndex, 7)
    }

    func testRealDetectorSplitsEnglishAndVietnamese() {
        let map = TokenIndexMap(text: "This is a simple English sentence. Đây là một câu tiếng Việt đơn giản.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en")
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[1].language, "vi")
    }
}
