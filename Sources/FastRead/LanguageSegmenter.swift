import Foundation

/// Language segmenter (auto-switch Layer 2 — Manh 2026-12-01): split the
/// reader text into per-language segments, one per sentence run, so the
/// voice can switch language mid-text. Sentences come from the token
/// map (one source of truth, no duplicated sentence logic); each
/// sentence is detected with the existing `LanguageDetector` (hints,
/// NO languageConstraints — constraints broke detection, see
/// `LanguageDetector.swift`). A short or uncertain sentence does NOT
/// switch the voice — it keeps the previous segment's language. The
/// first sentence falls back to the caller's language (whole-text
/// detection) when unreliable. Nothing uses this yet — the driver
/// wiring comes in a later step.
struct LanguageSegmenter {
    /// One language segment: the text range (UTF-16, in the map's
    /// text) plus the token range it covers and the language to
    /// speak it in.
    struct Segment {
        let range: NSRange
        let language: String
        let firstTokenIndex: Int
        let lastTokenIndex: Int
    }

    /// Segments for the tokens from `tokenIndex` onward. The first
    /// segment starts at `tokenIndex` even mid-sentence (a resume),
    /// but its language is detected from the whole sentence (more
    /// text = more reliable). `detect` is injectable so tests can
    /// drive the merge / inherit rules without the real recognizer.
    static func segments(
        for map: TokenIndexMap,
        from tokenIndex: Int = 0,
        fallbackLanguage: String,
        // Closure, not a bare function reference: detectWithConfidence takes 3 args.
        detect: (String) -> DetectionResult = { LanguageDetector.detectWithConfidence($0) }
    ) -> [Segment] {
        guard !map.tokens.isEmpty,
              map.tokens.indices.contains(tokenIndex) else { return [] }
        let nsText = map.text as NSString

        // Sentences in reading order, from the sentence holding
        // `tokenIndex` onward. A sentence is a run of tokens sharing
        // one sentenceIndex.
        var sentences: [(first: Int, last: Int)] = []
        var current = (first: tokenIndex, last: tokenIndex)
        for index in (tokenIndex + 1)..<map.tokens.count {
            if map.tokens[index].sentenceIndex == map.tokens[current.last].sentenceIndex {
                current.last = index
            } else {
                sentences.append(current)
                current = (first: index, last: index)
            }
        }
        sentences.append(current)

        var segments: [Segment] = []
        for sentence in sentences {
            // Detect on the WHOLE sentence (first token to last token
            // end) even when the segment starts mid-sentence — more
            // text, more reliable detection.
            let sentenceFirst = firstTokenIndex(ofSentenceContaining: sentence.first, in: map)
            let sentenceText = nsText.substring(with: NSRange(
                location: map.tokens[sentenceFirst].range.location,
                length: map.tokens[sentence.last].range.upperBound - map.tokens[sentenceFirst].range.location
            ))
            let result = detect(sentenceText)
            let language: String
            if result.isReliable, let detected = result.language {
                language = detected
            } else {
                // Short or uncertain: keep the previous voice.
                language = segments.last?.language ?? fallbackLanguage
            }

            if segments.last?.language == language {
                // Same language as the previous segment: extend it.
                let previous = segments.removeLast()
                segments.append(Segment(
                    range: NSRange(
                        location: previous.range.location,
                        length: map.tokens[sentence.last].range.upperBound - previous.range.location
                    ),
                    language: language,
                    firstTokenIndex: previous.firstTokenIndex,
                    lastTokenIndex: sentence.last
                ))
            } else {
                segments.append(Segment(
                    range: NSRange(
                        location: map.tokens[sentence.first].range.location,
                        length: map.tokens[sentence.last].range.upperBound - map.tokens[sentence.first].range.location
                    ),
                    language: language,
                    firstTokenIndex: sentence.first,
                    lastTokenIndex: sentence.last
                ))
            }
        }
        return segments
    }

    /// First token of the sentence holding `tokenIndex` (walks back
    /// while the sentenceIndex matches).
    private static func firstTokenIndex(ofSentenceContaining tokenIndex: Int, in map: TokenIndexMap) -> Int {
        var first = tokenIndex
        while first > 0, map.tokens[first - 1].sentenceIndex == map.tokens[tokenIndex].sentenceIndex {
            first -= 1
        }
        return first
    }
}
