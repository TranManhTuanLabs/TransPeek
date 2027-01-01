import XCTest

@testable import TransPeek

/// LanguageSegmenter tests (auto-switch Layer 2, step 1, word-level —
/// Manh 2026-12-01): the segment rules — one segment per run of
/// same-language words, an unsure word keeps the previous voice, the
/// first word falls back when unreliable, and a resume starts at the
/// cursor. The fake detector drives the rules deterministically; one
/// test uses the real recognizer on clear EN/VI words.
final class LanguageSegmenterTests: XCTestCase {
    /// Fake detector (per word): "vi" for a word holding a
    /// Vietnamese diacritic or "Xin", unreliable for "OK.", "en"
    /// otherwise. Mirrors what the real recognizer does on the
    /// test words (diacritics are the Vietnamese tell).
    private func fakeDetect(_ word: String) -> DetectionResult {
        if word.trimmingCharacters(in: .whitespacesAndNewlines) == "OK." {
            return DetectionResult(language: nil, confidence: 0, isReliable: false)
        }
        if word.contains("Xin") || word.contains(where: { !$0.isASCII }) {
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

    func testUncertainWordKeepsPreviousLanguage() {
        let map = TokenIndexMap(text: "Hello world. OK. Xin chào.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        // "OK." is unreliable, so it stays English and merges with
        // the first segment; the Vietnamese words are their own.
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 2)
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual(segments[1].firstTokenIndex, 3)
        XCTAssertEqual(segments[1].lastTokenIndex, 4)
    }

    func testFirstWordUnreliableUsesFallback() {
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

    func testResumeStartsAtCursor() {
        let map = TokenIndexMap(text: "Hello world. This is a test. Xin chào.")
        // Resume at token 3 ("is"): the first segment starts at
        // token 3 and runs to the end of the English words.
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

    func testEnglishWordInsideVietnameseSwitchesVoice() {
        // The point of word-level detection (Manh 2026-12-01): an
        // English word inside a Vietnamese sentence is spoken in an
        // English voice, not the Vietnamese one.
        let map = TokenIndexMap(text: "Tăng Quality, Gratitude, giảm Envy.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "vi", detect: fakeDetect)
        XCTAssertEqual(segments.count, 4)
        XCTAssertEqual(segments.map(\.language), ["vi", "en", "vi", "en"])
        XCTAssertEqual(segments[0].firstTokenIndex, 0) // "Tăng"
        XCTAssertEqual(segments[0].lastTokenIndex, 0)
        XCTAssertEqual(segments[1].firstTokenIndex, 1) // "Quality, Gratitude,"
        XCTAssertEqual(segments[1].lastTokenIndex, 2)
        XCTAssertEqual(segments[2].firstTokenIndex, 3) // "giảm"
        XCTAssertEqual(segments[2].lastTokenIndex, 3)
        XCTAssertEqual(segments[3].firstTokenIndex, 4) // "Envy."
        XCTAssertEqual(segments[3].lastTokenIndex, 4)
    }

    func testShortWordDetectedAsEnglishKeepsPreviousLanguage() {
        // "tra"/"an" read as English (Manh 2026-12-03): in a Vietnamese
        // sentence both are Vietnamese, but the recognizer + the English
        // hint call them English. A short word (≤3 letters) defaulting to
        // English keeps the previous voice, so the whole sentence is one
        // Vietnamese segment. The fake detector returns "en" for ASCII words.
        let map = TokenIndexMap(text: "Kiểm tra an toàn rất tốt.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "vi", detect: fakeDetect)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].language, "vi")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 5)
    }

    func testShortWordAfterEnglishBeforeVietnameseStartsVietnameseRun() {
        // "tra"/"an"/"em"/"hay" after an English word (Manh 2026-12-03):
        // keeping the previous voice is not enough — the previous word
        // is English. The next word is reliably Vietnamese, so the short
        // word starts that run instead of staying English.
        let map = TokenIndexMap(text: "Hello em khỏe không?")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "vi", detect: fakeDetect)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments.map(\.language), ["en", "vi"])
        XCTAssertEqual(segments[0].firstTokenIndex, 0) // "Hello"
        XCTAssertEqual(segments[0].lastTokenIndex, 0)
        XCTAssertEqual(segments[1].firstTokenIndex, 1) // "em khỏe không?"
        XCTAssertEqual(segments[1].lastTokenIndex, 3)
    }

    func testShortWordAtStartBeforeVietnameseIsVietnamese() {
        // First word, no previous voice: "Em" looks ahead to "chào"
        // (reliably Vietnamese) and starts that run, even though the
        // fallback is English.
        let map = TokenIndexMap(text: "Em chào anh")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].language, "vi")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 2)
    }

    func testShortWordAtEndAfterEnglishUsesFallback() {
        // No next word to look ahead to: "em" after "Hello" falls back
        // to the caller's language (Vietnamese text), not English.
        let map = TokenIndexMap(text: "Hello em")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "vi", detect: fakeDetect)
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments.map(\.language), ["en", "vi"])
        XCTAssertEqual(segments[0].firstTokenIndex, 0) // "Hello"
        XCTAssertEqual(segments[0].lastTokenIndex, 0)
        XCTAssertEqual(segments[1].firstTokenIndex, 1) // "em"
        XCTAssertEqual(segments[1].lastTokenIndex, 1)
    }

    func testFourLetterWordDetectedAsEnglishFollowsVietnameseNeighbours() {
        // "ghen" (4 letters, Manh 2026-12-03): "Ghen tị" reads English in
        // build #469 — the ≤3-letter rule missed it. A 4-letter word
        // defaulting to English follows its Vietnamese neighbours, but
        // only when no neighbour is English (a real "test"/"This" stays English).
        let map = TokenIndexMap(text: "Ghen tị là xấu.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en", detect: fakeDetect)
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].language, "vi")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 3)
    }

    func testThreeLetterWordConStaysVietnameseAfterEnglishWord() {
        // "con" (3 letters, Manh 2026-12-03): "con đàn ông" in the sample
        // status reads English in build #469. It follows the Vietnamese
        // words around it ("các" before, "đàn" after), while "manly"
        // keeps its own English segment.
        let map = TokenIndexMap(text: "Tại sao manly lại không thích các con đàn ông?")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "vi", detect: fakeDetect)
        XCTAssertEqual(segments.count, 3)
        XCTAssertEqual(segments.map(\.language), ["vi", "en", "vi"])
        XCTAssertEqual(segments[0].firstTokenIndex, 0) // "Tại sao"
        XCTAssertEqual(segments[0].lastTokenIndex, 1)
        XCTAssertEqual(segments[1].firstTokenIndex, 2) // "manly"
        XCTAssertEqual(segments[1].lastTokenIndex, 2)
        XCTAssertEqual(segments[2].firstTokenIndex, 3) // "lại ... con ... ông?"
        XCTAssertEqual(segments[2].lastTokenIndex, 9)
    }

    func testCandidateLanguageSwitchesVoice() {
        // Switch only to a language in the candidate set.
        let map = TokenIndexMap(text: "Hello Bonjour monde")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "en",
            candidateLanguages: ["en", "fr"],
            detect: candidateFakeDetect
        )
        XCTAssertEqual(segments.map(\.language), ["en", "fr"])
        XCTAssertEqual(segments[1].firstTokenIndex, 1)
        XCTAssertEqual(segments[1].lastTokenIndex, 2)
    }

    func testOutsideCandidateKeepsPreviousVoice() {
        // Treat an outside-candidate detection as unsure.
        let map = TokenIndexMap(text: "Hello Bonjour monde")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "en",
            candidateLanguages: ["en", "vi"],
            detect: candidateFakeDetect
        )
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].lastTokenIndex, 2)
    }

    func testOutsideCandidateFirstWordFollowsNeighbours() {
        // Sequence scoring: an outside-candidate first word follows
        // the English run after it instead of forcing the fallback.
        let map = TokenIndexMap(text: "Bonjour Hello")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["en", "vi"],
            detect: candidateFakeDetect
        )
        XCTAssertEqual(segments.map(\.language), ["en"])
    }

    func testOutsideCandidateNextWordDoesNotRescueShortWord() {
        // Do not let an outside-candidate next word start a run.
        let map = TokenIndexMap(text: "Hello em Bonjour")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["en", "vi"],
            detect: candidateFakeDetect
        )
        XCTAssertEqual(segments.map(\.language), ["en", "vi"])
        XCTAssertEqual(segments[1].firstTokenIndex, 1)
        XCTAssertEqual(segments[1].lastTokenIndex, 2)
    }

    func testEnglishOutsideCandidatesDoesNotSwitch() {
        // Keep one voice when English is not a candidate.
        let map = TokenIndexMap(text: "Hello Xin chào")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["vi"],
            detect: fakeDetect
        )
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments[0].language, "vi")
    }

    func testCandidateMatchingNormalizesChineseScript() {
        // Match Chinese by script, not by region alone.
        let map = TokenIndexMap(text: "Hello 你好")
        let detect: (String) -> DetectionResult = { word in
            word == "Hello"
                ? DetectionResult(language: "en", confidence: 0.9, isReliable: true)
                : DetectionResult(language: "zh-Hans", confidence: 0.9, isReliable: true)
        }
        let traditionalOnly = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "en",
            candidateLanguages: ["en", "zh-HK"],
            detect: detect
        )
        let simplified = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "en",
            candidateLanguages: ["en", "zh-CN"],
            detect: detect
        )
        XCTAssertEqual(traditionalOnly.map(\.language), ["en", "zh-Hant"])
        XCTAssertEqual(simplified.map(\.language), ["en", "zh-Hans"])
    }

    // No recognizer hypotheses: sequence tests drive the scorer only.
    private func noDetect(_ word: String) -> DetectionResult {
        DetectionResult(language: nil, confidence: 0, isReliable: false)
    }

    func testSequenceScoredSampleSwitchesStrongWordsOnly() {
        // The shared Mac/Windows sample (Manh 2026-12-12): strong
        // English words switch alone, Vietnamese runs stay Vietnamese.
        let map = TokenIndexMap(
            text: "Honestly, timeline này hơi challenging nhưng quy trình vẫn deliver đúng deadline."
        )
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["en", "vi"],
            coreLanguages: ["en", "vi"],
            detect: noDetect
        )
        XCTAssertEqual(
            segments.map(\.language),
            ["en", "vi", "en", "vi", "en", "vi", "en"]
        )
        XCTAssertEqual(segments[0].lastTokenIndex, 1) // "Honestly, timeline"
        XCTAssertEqual(segments[3].firstTokenIndex, 5) // "nhưng quy trình vẫn"
        XCTAssertEqual(segments[3].lastTokenIndex, 8)
    }

    func testSequenceScoredShortVietnameseWordsStayVietnamese() {
        // "tra xem" and "hay" are Vietnamese here, not English.
        let map = TokenIndexMap(
            text: "Anh tra xem hôm nay hay ngày mai thì optimize được, đừng overthinking nữa."
        )
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["en", "vi"],
            coreLanguages: ["en", "vi"],
            detect: noDetect
        )
        XCTAssertEqual(segments.map(\.language), ["vi", "en", "vi", "en", "vi"])
        XCTAssertEqual(segments[0].lastTokenIndex, 8)
    }

    func testSequenceScoredExtraLanguageDoesNotStealSharedWord() {
        // "in" is shared en/de/nl; extra languages must not steal it
        // from the Vietnamese run around it.
        let map = TokenIndexMap(text: "Máy in mới rất tốt.")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["en", "vi", "de", "nl", "fr"],
            coreLanguages: ["en", "vi"],
            detect: noDetect
        )
        XCTAssertEqual(segments.map(\.language), ["vi"])
    }

    func testSequenceScoredExtraLanguageRunSwitches() {
        // A real French run switches even though French is extra.
        let map = TokenIndexMap(text: "Xin chào bonjour merci beaucoup bạn.")
        let segments = LanguageSegmenter.segments(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["en", "vi", "fr"],
            coreLanguages: ["en", "vi"],
            detect: noDetect
        )
        XCTAssertEqual(segments.map(\.language), ["vi", "fr", "vi"])
    }

    // Fake detector for candidate-set tests.
    private func candidateFakeDetect(_ word: String) -> DetectionResult {
        if word == "Bonjour" || word == "monde" {
            return DetectionResult(language: "fr", confidence: 0.9, isReliable: true)
        }
        return DetectionResult(language: "en", confidence: 0.9, isReliable: true)
    }

    func testRealDetectorSplitsEnglishAndVietnamese() {
        // Every Vietnamese word here carries a distinctive
        // diacritic (ế ớ ộ ệ ấ ẹ), so the real recognizer should
        // read them as Vietnamese even one word at a time.
        let map = TokenIndexMap(text: "This is a simple English sentence. Thế giới tiếng Việt rất đẹp.")
        let segments = LanguageSegmenter.segments(for: map, fallbackLanguage: "en")
        XCTAssertEqual(segments.count, 2)
        XCTAssertEqual(segments[0].language, "en")
        XCTAssertEqual(segments[0].firstTokenIndex, 0)
        XCTAssertEqual(segments[0].lastTokenIndex, 5)
        XCTAssertEqual(segments[1].language, "vi")
        XCTAssertEqual(segments[1].firstTokenIndex, 6)
        XCTAssertEqual(segments[1].lastTokenIndex, 11)
    }
}
