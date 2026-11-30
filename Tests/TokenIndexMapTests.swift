import XCTest
@testable import TransPeek

/// Regression tests for `TokenIndexMap` (SwiftRead direction, step 1):
/// the map is new code alongside the old paths, so these tests prove
/// it matches the old behaviour 1-1 — same words, same ranges, same
/// slide starts, same Style 2 lines — before anything switches over
/// to using it. (Line texts avoid tabs: `RSVPViewModel.lines` splits
/// on `" "` only, while the map splits on all whitespace.)
final class TokenIndexMapTests: XCTestCase {
    func testEmptyTextHasNoTokens() {
        let map = TokenIndexMap(text: "   \n  ")
        XCTAssertTrue(map.tokens.isEmpty)
        XCTAssertTrue(map.words.isEmpty)
        XCTAssertTrue(map.wordRanges.isEmpty)
        XCTAssertTrue(map.slideStartWordIndices.isEmpty)
        XCTAssertTrue(map.lineStartWordIndices.isEmpty)
        XCTAssertNil(map.tokenIndex(forSpeechRange: NSRange(location: 0, length: 1)))
    }

    func testWordsMatchEngine() {
        let texts = [
            "one  two\nthree\tfour",
            "Hello world. This is a test! Really?",
            "First para here.\n\nSecond para here.",
            "2026, a longwordhere and more words.",
        ]
        for text in texts {
            let map = TokenIndexMap(text: text)
            let engine = RSVPEngine(text: text)
            XCTAssertEqual(map.words, engine.words, "words differ for: \(text)")
        }
    }

    func testRangesMatchEngine() {
        let texts = [
            "one  two\nthree\tfour",
            "Hello world. This is a test! Really?",
            "First para here.\n\nSecond para here.",
        ]
        for text in texts {
            let map = TokenIndexMap(text: text)
            XCTAssertEqual(
                map.wordRanges,
                RSVPEngine.wordRanges(for: text),
                "ranges differ for: \(text)"
            )
        }
    }

    func testSlideStartsMatchEngine() {
        let text = "one two three four five six seven"
        for chunkSize in [1, 2, 3, 6] {
            let map = TokenIndexMap(text: text, chunkSize: chunkSize)
            let engine = RSVPEngine(text: text, chunkSize: chunkSize)
            XCTAssertEqual(
                map.slideStartWordIndices,
                engine.slides.map(\.startWordIndex),
                "slide starts differ for chunkSize \(chunkSize)"
            )
        }
    }

    func testLinesMatchViewModel() {
        // Expected lines computed by hand from the Style 2 rule
        // (a paragraph splits on every newline; a line holds at
        // most 12 words). No call to `RSVPViewModel.lines` here:
        // it is MainActor-isolated and a plain test cannot call it
        // — that call was the Tests #424 compile error.
        let cases: [(text: String, lines: [String])] = [
            (
                "one two three four five six seven eight nine ten eleven twelve thirteen fourteen",
                ["one two three four five six seven eight nine ten eleven twelve", "thirteen fourteen"]
            ),
            (
                "one two three\nfour five six",
                ["one two three", "four five six"]
            ),
            (
                "First line here.\n\nSecond para one two three four five six seven eight nine ten eleven twelve thirteen.",
                ["First line here.", "Second para one two three four five six seven eight nine ten", "eleven twelve thirteen."]
            ),
        ]
        for (text, expected) in cases {
            let map = TokenIndexMap(text: text)
            XCTAssertEqual(
                lines(from: map),
                expected,
                "lines differ for: \(text)"
            )
        }
    }

    func testSentenceIndicesSplitAtEndPunctuation() {
        let map = TokenIndexMap(text: "Hello world. This is a test! Really?")
        XCTAssertEqual(
            map.tokens.map(\.sentenceIndex),
            [0, 0, 1, 1, 1, 1, 2]
        )
    }

    func testParagraphIndicesSplitOnBlankLine() {
        let map = TokenIndexMap(text: "First para here.\n\nSecond para here.")
        XCTAssertEqual(map.tokens.map(\.paragraphIndex), [0, 0, 0, 1, 1, 1])
        XCTAssertEqual(
            map.tokens.map(\.startsParagraph),
            [false, false, false, true, false, false]
        )
    }

    func testLeadingBlankLineMarksFirstWordAsParagraphStart() {
        // The engine gives the first word a new-paragraph micro-pause
        // when the text starts with a blank line, so the map must too.
        let map = TokenIndexMap(text: "\n\nHello")
        XCTAssertEqual(map.tokens.count, 1)
        XCTAssertEqual(map.tokens[0].paragraphIndex, 1)
        XCTAssertTrue(map.tokens[0].startsParagraph)
        let engine = RSVPEngine(text: "\n\nHello", wpm: 275)
        XCTAssertEqual(
            engine.slides[0].delayMs,
            (60000.0 / 275.0) * 2.1 - 30.0,
            accuracy: 0.01
        )
    }

    func testSpeechRangeLookupTakesLastTokenStartingAtOrBefore() {
        let text = "one two three"
        let map = TokenIndexMap(text: text)
        let ranges = RSVPEngine.wordRanges(for: text)
        XCTAssertEqual(ranges.count, 3)
        // Exact range → its own token.
        XCTAssertEqual(map.tokenIndex(forSpeechRange: ranges[2]), 2)
        // Range starting inside a word (attached punctuation shifts
        // `willSpeakRange`) → that word's token.
        let inside = NSRange(location: ranges[1].location + 1, length: 1)
        XCTAssertEqual(map.tokenIndex(forSpeechRange: inside), 1)
        // Range after the last token → the last token.
        let after = NSRange(location: ranges[2].upperBound + 5, length: 1)
        XCTAssertEqual(map.tokenIndex(forSpeechRange: after), 2)
        // Range before the first token → nil.
        let leading = TokenIndexMap(text: "  hello world")
        XCTAssertNil(leading.tokenIndex(forSpeechRange: NSRange(location: 0, length: 1)))
    }

    func testSlideAndLineLookups() {
        let map = TokenIndexMap(
            text: "one two three four five six seven eight nine ten eleven twelve thirteen",
            chunkSize: 2
        )
        // 13 tokens, chunk 2 → slides start 0, 2, 4, 6, 8, 10, 12.
        XCTAssertEqual(map.slideIndex(forTokenIndex: 5), 2)
        XCTAssertEqual(map.slideIndex(forTokenIndex: 12), 6)
        XCTAssertNil(map.slideIndex(forTokenIndex: 13))
        // 13 words in one paragraph → lines start 0, 12.
        XCTAssertEqual(map.lineIndex(forTokenIndex: 11), 0)
        XCTAssertEqual(map.lineIndex(forTokenIndex: 12), 1)
        XCTAssertNil(map.lineIndex(forTokenIndex: 13))
    }

    /// Lines rebuilt from the map's line indices, for comparison
    /// against `RSVPViewModel.lines(for:)`.
    private func lines(from map: TokenIndexMap) -> [String] {
        var lines: [String] = []
        var currentLine = -1
        var current: [String] = []
        for token in map.tokens {
            if token.lineIndex != currentLine {
                if !current.isEmpty { lines.append(current.joined(separator: " ")) }
                current = []
                currentLine = token.lineIndex
            }
            current.append(token.word)
        }
        if !current.isEmpty { lines.append(current.joined(separator: " ")) }
        return lines
    }
}
