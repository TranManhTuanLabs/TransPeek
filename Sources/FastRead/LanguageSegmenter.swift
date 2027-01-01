import Foundation

/// Language segmenter (auto-switch Layer 2): split reader text into
/// runs of same-language words, one segment per voice. With a
/// candidate set it uses sequence-scored auto-switch (ported from
/// Windows, proven in live logs 2026-12-12): every word scores
/// evidence for every candidate (`WordEvidenceScorer` plus the
/// recognizer's top hypotheses) and a Viterbi path picks the best
/// whole-sequence assignment — evidence + core prior, minus a
/// switch cost per voice change. Neighbours pull ambiguous short
/// words into the right run; a strong lone word still switches.
/// Without candidates it keeps the legacy per-word rules (the
/// rollback baseline): unsure words keep the previous voice and
/// short English-defaulting words follow their neighbours.
struct LanguageSegmenter {
    /// One language segment: text range plus token range + language.
    struct Segment {
        let range: NSRange
        let language: String
        let firstTokenIndex: Int
        let lastTokenIndex: Int
    }

    /// Segmentation plus diagnostics for the auto-switch log.
    struct Segmentation {
        let segments: [Segment]
        let coreLanguages: Set<String>
        let wordEvidence: [String]
        let margin: Double
        var fastTextUsed = false
    }

    // Path scoring constants, same as Windows (tuned from logs).
    private static let corePrior = 0.55
    private static let switchCost = 1.4
    private static let extraEntryCost = 1.2

    /// Segments only; see `segmentation` for diagnostics.
    static func segments(
        for map: TokenIndexMap,
        from tokenIndex: Int = 0,
        fallbackLanguage: String,
        candidateLanguages: Set<String>? = nil,
        coreLanguages: Set<String>? = nil,
        detect: (String) -> DetectionResult = { LanguageDetector.detectWithConfidence($0) }
    ) -> [Segment] {
        segmentation(
            for: map,
            from: tokenIndex,
            fallbackLanguage: fallbackLanguage,
            candidateLanguages: candidateLanguages,
            coreLanguages: coreLanguages,
            detect: detect
        ).segments
    }

    /// Segment with sequence scoring when candidates are supplied.
    static func segmentation(
        for map: TokenIndexMap,
        from tokenIndex: Int = 0,
        fallbackLanguage: String,
        candidateLanguages: Set<String>? = nil,
        coreLanguages: Set<String>? = nil,
        fastText: FastTextLanguageModel? = nil,
        detect: (String) -> DetectionResult = { LanguageDetector.detectWithConfidence($0) }
    ) -> Segmentation {
        guard !map.tokens.isEmpty,
              map.tokens.indices.contains(tokenIndex) else {
            return Segmentation(segments: [], coreLanguages: [], wordEvidence: [], margin: 0)
        }
        guard let candidateLanguages else {
            // Legacy per-word rules without a candidate set.
            let segments = legacySegments(
                for: map,
                from: tokenIndex,
                fallbackLanguage: fallbackLanguage,
                candidateLanguages: nil,
                detect: detect
            )
            return Segmentation(
                segments: segments,
                coreLanguages: [],
                wordEvidence: [],
                margin: 0
            )
        }
        return sequenceSegmentation(
            for: map,
            from: tokenIndex,
            fallbackLanguage: fallbackLanguage,
            candidateLanguages: candidateLanguages,
            coreLanguages: coreLanguages,
            fastText: fastText,
            detect: detect
        )
    }

    // Sequence-scored segmentation over the candidate set.
    private static func sequenceSegmentation(
        for map: TokenIndexMap,
        from tokenIndex: Int,
        fallbackLanguage: String,
        candidateLanguages: Set<String>,
        coreLanguages: Set<String>?,
        fastText: FastTextLanguageModel?,
        detect: (String) -> DetectionResult
    ) -> Segmentation {
        var candidates = Set(candidateLanguages.compactMap(ListeningLanguages.normalized))
        var fallback = ListeningLanguages.normalized(fallbackLanguage) ?? fallbackLanguage
        if candidates.isEmpty { candidates = [fallback] }
        if !candidates.contains(fallback) {
            fallback = candidates.contains("en") ? "en" : candidates.sorted()[0]
        }

        let indices = Array(tokenIndex..<map.tokens.count)
        let words = indices.map { map.tokens[$0].word }

        // Per-word evidence: scorer tables + recognizer hypotheses.
        var evidence: [[String: Double]] = []
        var sentenceStart = true
        for word in words {
            var scores = WordEvidenceScorer.score(
                word: word,
                candidates: candidates,
                sentenceStart: sentenceStart
            )
            // Recognizer hypotheses help longer words only; short
            // words are where its English hint misleads.
            if word.filter(\.isLetter).count >= 4 {
                for hypothesis in detect(word).hypotheses {
                    guard let language = ListeningLanguages.normalized(hypothesis.language),
                          candidates.contains(language) else { continue }
                    scores[language, default: 0] += hypothesis.confidence * 1.5
                }
            }
            // fastText capped evidence: one more source in the
            // same Viterbi; absent model = old path.
            if let fastText {
                for (language, value) in fastText.evidence(
                    word: word, candidates: candidates
                ) {
                    scores[language, default: 0] += value
                }
            }
            evidence.append(scores)
            let trimmed = word.trimmingCharacters(
                in: CharacterSet(charactersIn: "\"'”)] }")
            )
            sentenceStart = trimmed.hasSuffix(".")
                || trimmed.hasSuffix("!")
                || trimmed.hasSuffix("?")
        }

        // Core tier: formula languages plus the dominant language.
        var core: Set<String> = [fallback]
        if candidates.contains("en") { core.insert("en") }
        if let coreLanguages {
            core.formUnion(
                coreLanguages.compactMap(ListeningLanguages.normalized)
                    .filter(candidates.contains)
            )
        }
        var totals: [String: Double] = [:]
        for scores in evidence {
            for (language, value) in scores {
                totals[language, default: 0] += value
            }
        }
        if let dominant = totals.max(by: { $0.value < $1.value }),
           dominant.value >= 6 {
            core.insert(dominant.key)
        }
        core.formIntersection(candidates)

        // Deterministic candidate order: fallback, core, extra.
        let ordered = [fallback]
            + core.subtracting([fallback]).sorted()
            + candidates.subtracting(core).sorted()
        let (path, margin) = bestPath(
            candidates: ordered,
            core: core,
            evidence: evidence
        )

        // Merge consecutive same-language tokens into segments.
        var segments: [Segment] = []
        var start = 0
        for position in 1...words.count {
            if position < words.count, path[position] == path[start] { continue }
            let first = map.tokens[indices[start]]
            let last = map.tokens[indices[position - 1]]
            segments.append(Segment(
                range: NSRange(
                    location: first.range.location,
                    length: last.range.upperBound - first.range.location
                ),
                language: path[start],
                firstTokenIndex: indices[start],
                lastTokenIndex: indices[position - 1]
            ))
            start = position
        }

        // Per-word top evidence for the diagnostics log.
        let wordEvidence = words.enumerated().map { position, word in
            let top = evidence[position]
                .sorted { $0.value > $1.value }
                .prefix(2)
                .map { "\($0.key):\(String(format: "%.1f", $0.value))" }
                .joined(separator: ",")
            return "\(word)[\(top)->\(path[position])]"
        }
        return Segmentation(
            segments: segments,
            coreLanguages: core,
            wordEvidence: wordEvidence,
            margin: margin,
            fastTextUsed: fastText != nil
        )
    }

    // Viterbi best language path plus margin over the runner-up.
    private static func bestPath(
        candidates: [String],
        core: Set<String>,
        evidence: [[String: Double]]
    ) -> (path: [String], margin: Double) {
        let states = candidates.count
        func wordScore(_ position: Int, _ state: Int) -> Double {
            (evidence[position][candidates[state]] ?? 0)
                + (core.contains(candidates[state]) ? corePrior : 0)
        }
        var score = (0..<states).map { wordScore(0, $0) }
        var back = [[Int]](
            repeating: [Int](repeating: 0, count: states),
            count: evidence.count
        )
        for position in 1..<evidence.count {
            var next = [Double](repeating: 0, count: states)
            for state in 0..<states {
                var best = -Double.infinity
                var bestFrom = state
                for from in 0..<states {
                    var value = score[from]
                    if from != state {
                        value -= switchCost
                        if !core.contains(candidates[state]) {
                            value -= extraEntryCost
                        }
                    }
                    if value > best {
                        best = value
                        bestFrom = from
                    }
                }
                next[state] = best + wordScore(position, state)
                back[position][state] = bestFrom
            }
            score = next
        }
        let ranked = score.enumerated().sorted { $0.element > $1.element }
        let margin = ranked.count > 1
            ? ranked[0].element - ranked[1].element
            : ranked[0].element
        var path = [String](repeating: candidates[0], count: evidence.count)
        var state = ranked[0].offset
        for position in stride(from: evidence.count - 1, through: 0, by: -1) {
            path[position] = candidates[state]
            state = back[position][state]
        }
        return (path, margin)
    }

    /// Segments for the tokens from `tokenIndex` onward. The first
    /// segment starts at `tokenIndex` (a resume starts mid-text).
    /// `detect` is injectable so tests can drive the merge / inherit
    /// rules without the real recognizer.
    private static func legacySegments(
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
