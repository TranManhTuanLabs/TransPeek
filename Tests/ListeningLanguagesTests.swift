import XCTest

@testable import TransPeek

/// ListeningLanguages tests (hybrid auto-switch — Manh 2026-12-12):
/// the candidate set is generated from the formula languages plus
/// installed-voice languages, with detector and voice codes normalized
/// to the same form.
final class ListeningLanguagesTests: XCTestCase {
    func testCandidateSetUsesFormulaAndInstalledVoices() {
        // Build a set without a hard-coded language pair.
        let candidates = ListeningLanguages.candidateSet(
            voiceLanguages: ["fr-FR", "ja-JP", "en-GB"],
            systemLanguage: "fr-FR",
            sourceLanguage: "auto",
            targetLanguage: "vi",
            fallbackLanguage: "de-DE"
        )

        XCTAssertEqual(candidates, ["en", "fr", "ja", "vi", "de"])
    }

    func testExplicitSourceLanguageIsIncluded() {
        // Include a directly chosen source language.
        let candidates = ListeningLanguages.candidateSet(
            voiceLanguages: [],
            systemLanguage: "en-US",
            sourceLanguage: "ko",
            targetLanguage: "vi",
            fallbackLanguage: "en"
        )

        XCTAssertEqual(candidates, ["en", "ko", "vi"])
    }

    func testNormalizationMatchesDetectorAndVoiceCodes() {
        // Normalize script, region, and legacy language codes.
        XCTAssertEqual(ListeningLanguages.normalized("zh-CN"), "zh-Hans")
        XCTAssertEqual(ListeningLanguages.normalized("zh-HK"), "zh-Hant")
        XCTAssertEqual(ListeningLanguages.normalized("zh-Hant-TW"), "zh-Hant")
        XCTAssertEqual(ListeningLanguages.normalized("pt-PT"), "pt-BR")
        XCTAssertEqual(ListeningLanguages.normalized("iw-IL"), "he")
        XCTAssertEqual(ListeningLanguages.normalized("in-ID"), "id")
        XCTAssertEqual(ListeningLanguages.normalized("tl-PH"), "fil")
        XCTAssertEqual(ListeningLanguages.normalized("no-NO"), "nb")
        XCTAssertNil(ListeningLanguages.normalized("auto"))
        XCTAssertNil(ListeningLanguages.normalized("  "))
        XCTAssertNil(ListeningLanguages.normalized(nil))
    }
}
