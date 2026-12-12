import XCTest

@testable import TransPeek

/// WordEvidenceScorer tests (sequence-scored auto-switch port,
/// Manh 2026-12-12): overlap scores every candidate, strong lone
/// English words score enough to switch, shared short words stay
/// weak, and script/diacritic evidence is decisive.
final class WordEvidenceScorerTests: XCTestCase {
    // Shared short words score weakly for every language using them.
    func testSharedWordScoresEveryCandidate() {
        let scores = WordEvidenceScorer.score(
            word: "in",
            candidates: ["en", "de", "nl", "vi"]
        )
        XCTAssertEqual(scores["en"] ?? 0, 1.2, accuracy: 0.001)
        XCTAssertEqual(scores["de"] ?? 0, 1.2, accuracy: 0.001)
        XCTAssertEqual(scores["nl"] ?? 0, 1.2, accuracy: 0.001)
        XCTAssertNil(scores["vi"])
    }

    // Strong lone English words carry switch-level evidence.
    func testStrongEnglishWordsScoreHigh() {
        let candidates: Set<String> = ["en", "vi"]
        let timeline = WordEvidenceScorer.score(word: "timeline", candidates: candidates)
        XCTAssertGreaterThan(timeline["en"] ?? 0, 4)
        let honestly = WordEvidenceScorer.score(
            word: "Honestly,",
            candidates: candidates,
            sentenceStart: true
        )
        XCTAssertGreaterThan(honestly["en"] ?? 0, 4)
    }

    // Vietnamese tone marks and undiacritized words score Vietnamese.
    func testVietnameseEvidence() {
        let candidates: Set<String> = ["en", "vi"]
        let marked = WordEvidenceScorer.score(word: "quy", candidates: candidates)
        XCTAssertGreaterThan(marked["vi"] ?? 0, 0)
        let tone = WordEvidenceScorer.score(word: "trình", candidates: candidates)
        XCTAssertGreaterThanOrEqual(tone["vi"] ?? 0, 8)
        let hay = WordEvidenceScorer.score(word: "hay", candidates: candidates)
        XCTAssertEqual(hay["vi"] ?? 0, 2.5, accuracy: 0.001)
        XCTAssertNil(hay["en"])
    }

    // Script evidence matches normalized candidate codes.
    func testScriptEvidenceNormalizesCandidates() {
        let simplified = WordEvidenceScorer.score(
            word: "你好",
            candidates: ["en", "zh-Hans"]
        )
        XCTAssertEqual(simplified["zh-Hans"] ?? 0, 8, accuracy: 0.001)
        let traditionalOnly = WordEvidenceScorer.score(
            word: "你好",
            candidates: ["en", "zh-Hant"]
        )
        XCTAssertEqual(traditionalOnly["zh-Hant"] ?? 0, 8, accuracy: 0.001)
    }

    // Neutral tokens score nothing anywhere.
    func testNeutralTokensScoreZero() {
        let candidates: Set<String> = ["en", "vi"]
        XCTAssertTrue(WordEvidenceScorer.score(word: "123", candidates: candidates).isEmpty)
        XCTAssertTrue(WordEvidenceScorer.score(word: "https://example.com", candidates: candidates).isEmpty)
    }
}
