import Foundation

/// Language segmenter (auto-switch Layer 2 — Manh 2026-12-01): split the
/// reader text into runs of same-language words, so the voice can switch
/// language mid-sentence. Each word is detected on its own with the
/// existing `LanguageDetector` (hints, NO languageConstraints —
/// constraints broke detection, see `LanguageDetector.swift`); a word
/// the detector is unsure about keeps the previous word's language,
/// and the first word falls back to the caller's language. A short
/// word (≤3 letters) read as English also keeps the previous voice —
/// it carries no signal and the English hint dominates (Manh 2026-12-03).
/// Consecutive same-language words merge into one segment (one utterance).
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
    /// segment starts at `tokenIndex` (a resume starts mid-text).
    /// `detect` is injectable so tests can drive the merge / inherit
    /// rules without the real recognizer.
    static func segments(
        for map: TokenIndexMap,
        from tokenIndex: Int = 0,
        fallbackLanguage: String,
        // Closure, not a bare function reference: detectWithConfidence takes 3 args.
        detect: (String) -> DetectionResult = { LanguageDetector.detectWithConfidence($0) }
    ) -> [Segment] {
        guard !map.tokens.isEmpty,
              map.tokens.indices.contains(tokenIndex) else { return [] }

        // Language of one word: the detector decides; an unsure word
        // keeps the previous word's language (or the fallback first).
        func language(of word: String, previous: String?) -> String {
            let result = detect(word)
            if result.isReliable, let detected = result.language {
                // Short word defaulting to English: keep the previous voice
                // (Manh 2026-12-03). "an"/"tra" are Vietnamese, but the
                // English hint (2.0 vs Vietnamese 0.2) makes the recognizer
                // call them English. A short word read as another language
                // overcame that prior, so trust it. Letters only ("tra," = 3).
                if detected == "en", word.filter(\.isLetter).count <= 3 {
                    return previous ?? fallbackLanguage
                }
                return detected
            }
            return previous ?? fallbackLanguage
        }

        var segments: [Segment] = []
        var currentLanguage: String? = nil
        var currentFirstTokenIndex = tokenIndex

        for index in tokenIndex..<map.tokens.count {
            let lang = language(of: map.tokens[index].word, previous: currentLanguage)
            if lang == currentLanguage {
                continue
            }
            // Language changed: close the previous segment, if any.
            if let current = currentLanguage {
                let first = map.tokens[currentFirstTokenIndex]
                let last = map.tokens[index - 1]
                segments.append(Segment(
                    range: NSRange(location: first.range.location, length: last.range.upperBound - first.range.location),
                    language: current,
                    firstTokenIndex: currentFirstTokenIndex,
                    lastTokenIndex: index - 1
                ))
            }
            currentLanguage = lang
            currentFirstTokenIndex = index
        }

        // Close the last segment.
        if let current = currentLanguage {
            let first = map.tokens[currentFirstTokenIndex]
            let last = map.tokens[map.tokens.count - 1]
            segments.append(Segment(
                range: NSRange(location: first.range.location, length: last.range.upperBound - first.range.location),
                language: current,
                firstTokenIndex: currentFirstTokenIndex,
                lastTokenIndex: map.tokens.count - 1
            ))
        }
        return segments
    }
}
