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
/// If the previous voice is English (or there is none) but the next word
/// is reliably another language, the short word starts that run; with no
/// neighbour to follow it falls back to the caller's language, so a short
/// Vietnamese word after an English word still reads Vietnamese. A
/// 4-letter word ("ghen", Manh 2026-12-03) follows the same idea but
/// only when the next word also confirms a non-English run — a real
/// 4-letter English word at the end ("Envy.") or next to an English
/// word ("test", "This") stays English.
/// Hybrid candidate set (Manh 2026-12-12): when the caller supplies
/// candidate languages, detection still runs unconstrained, but only a
/// candidate may switch the voice. A reliable detection outside the
/// set is treated as unsure and keeps the previous voice, or the
/// fallback for the first word.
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
        candidateLanguages: Set<String>? = nil,
        // Closure, not a bare function reference: detectWithConfidence takes 3 args.
        detect: (String) -> DetectionResult = { LanguageDetector.detectWithConfidence($0) }
    ) -> [Segment] {
        guard !map.tokens.isEmpty,
              map.tokens.indices.contains(tokenIndex) else { return [] }

        // Normalize the candidate gate and fallback for matching.
        let candidates = candidateLanguages.map {
            Set($0.compactMap(ListeningLanguages.normalized))
        }
        let effectiveFallback = candidates == nil
            ? fallbackLanguage
            : ListeningLanguages.normalized(fallbackLanguage) ?? fallbackLanguage

        // Return a reliable detection only when it may switch voices.
        func switchableLanguage(from result: DetectionResult) -> String? {
            guard result.isReliable, let detected = result.language else { return nil }
            guard let candidates else { return detected }
            guard let normalized = ListeningLanguages.normalized(detected),
                  candidates.contains(normalized) else { return nil }
            return normalized
        }

        // Language of one word: the detector decides; an unsure word
        // keeps the previous word's language (or the fallback first).
        // `next` is the next word's language when it is reliably NOT
        // English — a short word that defaults to English needs it.
        func language(of word: String, previous: String?, next: String?) -> String {
            let result = detect(word)
            if let detected = switchableLanguage(from: result) {
                if detected == "en" {
                    let letters = word.filter(\.isLetter).count
                    // Short word defaulting to English: it carries no signal
                    // (Manh 2026-12-03). "an"/"tra"/"em"/"hay" are Vietnamese,
                    // but the English hint (2.0 vs Vietnamese 0.2) makes the
                    // recognizer call them English. Keep the previous voice;
                    // if that is English (or none) but the next word is
                    // reliably another language, this word starts that run;
                    // with no neighbour to follow, use the fallback, so a
                    // short Vietnamese word after an English word still reads
                    // Vietnamese. A short word read as another language
                    // overcame that prior, so trust it. Letters only ("tra," = 3).
                    if letters <= 3 {
                        if let previous, previous != "en" {
                            return previous
                        }
                        if let next {
                            return next
                        }
                        return effectiveFallback
                    }
                    // 4 letters ("ghen", Manh 2026-12-03): same idea, but
                    // stricter — only when the next word also confirms a
                    // non-English run, so a real English word at the end
                    // ("Envy.", no next word) stays English. "Ghen" is
                    // saved by its next word ("tị").
                    if letters == 4 {
                        if let previous, previous != "en", let next, next != "en" {
                            return previous
                        }
                        if previous == nil, let next {
                            return next
                        }
                        if previous == nil, next == nil {
                            return effectiveFallback
                        }
                        return "en"
                    }
                }
                return detected
            }
            return previous ?? effectiveFallback
        }

        var segments: [Segment] = []
        var currentLanguage: String? = nil
        var currentFirstTokenIndex = tokenIndex

        for index in tokenIndex..<map.tokens.count {
            // Peek at the next word: a short word that defaults to English
            // needs to know if the following word is reliably another
            // language, so it can start that run instead of staying English.
            var nextLanguage: String? = nil
            if index + 1 < map.tokens.count {
                let nextResult = detect(map.tokens[index + 1].word)
                if let next = switchableLanguage(from: nextResult), next != "en" {
                    nextLanguage = next
                }
            }
            let lang = language(of: map.tokens[index].word, previous: currentLanguage, next: nextLanguage)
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
