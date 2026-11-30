import Foundation

/// Token index map (SwiftRead direction, step 1 — Manh 2026-11-29):
/// one token list for the reader, so every feature speaks in token
/// indices, not text strings. Built alongside the old paths, not
/// replacing them yet — nothing uses this map so far. A regression
/// test (`TokenIndexMapTests`) proves it matches the old behaviour
/// 1-1 (same words, same ranges, same slide starts, same Style 2
/// lines); the switch-over to using it happens in a later step.
///
/// A token is a word plus where it sits: its UTF-16 range in the
/// source text, and its sentence / paragraph / line / slide indices.
/// The split rules are the same as the existing code, so the map
/// agrees with it: paragraphs split on a blank line (`RSVPEngine`
/// rule), words split on whitespace, sentences end at `.` `!` `?`,
/// slides are sequential chunks, Style 2 lines are at most 12 words
/// with a new line at every newline (`RSVPViewModel.lines` rule).
struct TokenIndexMap {
    /// One token: a word plus its position in the text and in the
    /// sentence / paragraph / line / slide structure.
    struct Token {
        let word: String
        /// UTF-16 range of the word in the source text.
        let range: NSRange
        /// Sentence the word belongs to (0-based; a sentence ends
        /// at `.` `!` `?`).
        let sentenceIndex: Int
        /// Blank-line paragraph the word belongs to (0-based).
        let paragraphIndex: Int
        /// Line (Style 2, at most 12 words) the word belongs to.
        let lineIndex: Int
        /// Slide (sequential chunk) the word belongs to.
        let slideIndex: Int
        /// True when the word starts a new blank-line paragraph.
        let startsParagraph: Bool
    }

    /// The source text this map was built from.
    let text: String
    /// All tokens, in reading order.
    let tokens: [Token]
    /// Reading speed the slide starts were built for.
    let wpm: Int
    /// Words per slide the slide starts were built for.
    let chunkSize: Int

    /// All words, in reading order (same as `RSVPEngine.words`).
    var words: [String] { tokens.map(\.word) }
    /// UTF-16 ranges of each word (same as `RSVPEngine.wordRanges`).
    var wordRanges: [NSRange] { tokens.map(\.range) }
    /// First token index of each slide (same as the engine's
    /// `slides.map(\.startWordIndex)`).
    var slideStartWordIndices: [Int] {
        guard !tokens.isEmpty else { return [] }
        return stride(from: 0, to: tokens.count, by: chunkSize).map { $0 }
    }
    /// First token index of each Style 2 line.
    var lineStartWordIndices: [Int] {
        guard !tokens.isEmpty else { return [] }
        var starts: [Int] = []
        var currentLine = -1
        for (index, token) in tokens.enumerated() {
            if token.lineIndex != currentLine {
                starts.append(index)
                currentLine = token.lineIndex
            }
        }
        return starts
    }

    /// Build the map for `text`. The wpm / chunkSize are clamped the
    /// same way `RSVPEngine` clamps them, so the slide starts agree.
    init(text: String, wpm: Int = RSVPEngine.defaultWPM, chunkSize: Int = 1) {
        self.text = text
        self.wpm = max(50, min(RSVPEngine.maxWPM, wpm))
        self.chunkSize = max(RSVPEngine.chunkRange.lowerBound, min(RSVPEngine.chunkRange.upperBound, chunkSize))
        self.tokens = Self.buildTokens(text: text, chunkSize: self.chunkSize)
    }

    // MARK: - Lookups

    /// Token index for a speech range (the `willSpeakRange` the TTS
    /// delegate reports). The range can differ slightly from the
    /// `\S+` runs (attached punctuation), so this takes the last
    /// token starting at or before the range — never an exact match.
    /// Returns nil when the range starts before the first token.
    func tokenIndex(forSpeechRange range: NSRange) -> Int? {
        guard !tokens.isEmpty, range.location >= tokens[0].range.location else { return nil }
        var low = 0
        var high = tokens.count - 1
        var found = 0
        while low <= high {
            let mid = (low + high) / 2
            if tokens[mid].range.location <= range.location {
                found = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return found
    }

    /// Slide containing the token at `tokenIndex` (nil out of range).
    func slideIndex(forTokenIndex tokenIndex: Int) -> Int? {
        guard tokens.indices.contains(tokenIndex) else { return nil }
        return tokens[tokenIndex].slideIndex
    }

    /// Style 2 line containing the token at `tokenIndex` (nil out
    /// of range).
    func lineIndex(forTokenIndex tokenIndex: Int) -> Int? {
        guard tokens.indices.contains(tokenIndex) else { return nil }
        return tokens[tokenIndex].lineIndex
    }

    /// Sentence containing the token at `tokenIndex` (nil out of range).
    func sentenceIndex(forTokenIndex tokenIndex: Int) -> Int? {
        guard tokens.indices.contains(tokenIndex) else { return nil }
        return tokens[tokenIndex].sentenceIndex
    }

    // MARK: - Building

    /// Build the token list. Paragraphs split on a blank line (the
    /// engine's rule); words split on whitespace; a sentence ends at
    /// `.` `!` `?`; a Style 2 line breaks at every newline and at
    /// most 12 words; slides are sequential chunks of `chunkSize`.
    private static func buildTokens(text: String, chunkSize: Int) -> [Token] {
        let nsText = text as NSString
        // Word ranges: non-whitespace runs, the same split the
        // engine's `wordRanges` uses.
        let wordPattern = try? NSRegularExpression(pattern: "\\S+")
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = wordPattern?.matches(in: text, range: fullRange) ?? []
        guard !matches.isEmpty else { return [] }

        // Paragraph starts: blank lines (`\n` + optional spaces + `\n`),
        // the engine's rule. A token's paragraph is the paragraph
        // whose start is at or before the token.
        let paragraphSeparator = try? NSRegularExpression(pattern: "\\n\\s*\\n")
        let separators = paragraphSeparator?.matches(in: text, range: fullRange) ?? []
        var paragraphStarts: [Int] = [0]
        for match in separators {
            paragraphStarts.append(match.range.upperBound)
        }

        // Style 2 line breaks: a newline anywhere between two tokens
        // starts a new line group, and a group holds at most 12 words.
        // (The ViewModel's `lines(for:)` splits paragraphs on every
        // newline and chunks each at 12 words; the token list derives
        // the same lines from the ranges.)
        var tokens: [Token] = []
        var sentenceIndex = 0
        var paragraphIndex = 0
        var lineIndex = 0
        var lineWordCount = 0
        var previousRange: NSRange?

        for (index, match) in matches.enumerated() {
            let range = match.range
            let word = nsText.substring(with: range)

            // Paragraph: advance while the next paragraph starts at or
            // before this token.
            while paragraphIndex + 1 < paragraphStarts.count
                && paragraphStarts[paragraphIndex + 1] <= range.location {
                paragraphIndex += 1
            }
            // A token starts a paragraph when it is the first token
            // of a paragraph after the first (the engine's rule —
            // including a leading blank line, where the first word
            // is already in paragraph 1).
            let startsParagraph = paragraphIndex > 0
                && (index == 0 || tokens.last?.paragraphIndex != paragraphIndex)

            // Style 2 line: a newline between this token and the
            // previous one starts a new line; a full line (12 words)
            // also starts a new line.
            if let previous = previousRange {
                let gap = nsText.substring(with: NSRange(
                    location: previous.upperBound,
                    length: range.location - previous.upperBound
                ))
                if gap.contains("\n") {
                    lineIndex += 1
                    lineWordCount = 0
                }
            }
            if lineWordCount >= 12 {
                lineIndex += 1
                lineWordCount = 0
            }

            tokens.append(Token(
                word: word,
                range: range,
                sentenceIndex: sentenceIndex,
                paragraphIndex: paragraphIndex,
                lineIndex: lineIndex,
                slideIndex: index / chunkSize,
                startsParagraph: startsParagraph
            ))
            lineWordCount += 1
            previousRange = range

            // A sentence ends at `.` `!` `?` — the next token starts
            // a new sentence.
            if let last = word.last, last == "." || last == "!" || last == "?" {
                sentenceIndex += 1
            }
        }
        return tokens
    }
}
