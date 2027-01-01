import XCTest

@testable import TransPeek

/// fastText port tests (Manh 2026-12-15): inference reproduces the
/// reference log-ratios measured on Windows. Weights are CC BY-SA
/// and never committed, so model tests load a local copy only when
/// present and no-op in CI without it.
final class FastTextLanguageModelTests: XCTestCase {
    // Locate a local model copy, or nil (tests then no-op).
    private func loadLocal() -> FastTextLanguageModel? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates: [String?] = [
            ProcessInfo.processInfo.environment["FASTTEXT_MODEL"],
            home.appendingPathComponent(
                "Library/Application Support/TransPeek/lid.176.ftz"
            ).path,
            home.appendingPathComponent(
                "workspace/fasttext-spike/lid.176.ftz"
            ).path,
        ]
        for path in candidates {
            if let path, FileManager.default.fileExists(atPath: path) {
                return FastTextLanguageModel.load(
                    from: URL(fileURLWithPath: path)
                )
            }
        }
        return nil
    }

    // Reference en/vi log-ratios from real fastText.
    func testLogRatioMatchesReference() throws {
        guard let model = loadLocal() else { return }
        let cases: [(String, Double)] = [
            ("Quality", 5.54), ("Gratitude", 2.11), ("Envy", 2.38),
            ("fame", 3.87), ("match", 4.15), ("max", 3.16),
            ("Honestly", 3.49), ("optimize", 0.36),
            ("vinh", 2.09), ("danh", 1.46),
        ]
        for (word, expected) in cases {
            let ratio = try XCTUnwrap(
                model.logProbability(word: word, language: "en")
            ) - XCTUnwrap(model.logProbability(word: word, language: "vi"))
            XCTAssertEqual(ratio, expected, accuracy: 0.1, word)
        }
    }

    // Compact sample: English switches, Vietnamese holds.
    func testCompactSampleWithModel() {
        guard let model = loadLocal() else { return }
        let text = "Hôm nay team mình chốt timeline, Honestly deadline "
            + "rất gấp nên phải optimize quy trình, kiểm tra xem giai "
            + "đoạn challenging này có deliver đúng hạn không. Tăng "
            + "Quality, Gratitude, giảm Envy, tránh fame rỗng và vinh "
            + "danh, celebrity. Match với max, sang giao tiếp đời "
            + "thường, khoe ly cafe cũng vui."
        let map = TokenIndexMap(text: text)
        let result = LanguageSegmenter.segmentation(
            for: map,
            fallbackLanguage: "vi",
            candidateLanguages: ["vi", "en"],
            coreLanguages: ["vi", "en"],
            fastText: model,
            detect: { _ in
                DetectionResult(
                    language: "vi", confidence: 0, isReliable: false
                )
            }
        )
        XCTAssertTrue(result.fastTextUsed)
        let segments = result.segments.map {
            ($0.language, (text as NSString).substring(with: $0.range))
        }
        for word in ["team", "timeline", "Honestly", "deadline",
                     "optimize", "challenging", "deliver", "Quality",
                     "Gratitude", "Envy", "fame", "celebrity",
                     "Match", "max"] {
            XCTAssertTrue(
                segments.contains { $0.0 == "en" && $0.1.contains(word) },
                word
            )
        }
        for phrase in ["tra xem giai", "vinh danh", "sang giao",
                       "khoe ly cafe"] {
            XCTAssertTrue(
                segments.contains { $0.0 == "vi" && $0.1.contains(phrase) },
                phrase
            )
        }
    }

    // Syllable-shape gate separates the two directions.
    func testVietnameseSyllableShape() {
        for word in ["tra", "sang", "giao", "khoe", "giai", "vinh",
                     "danh", "cafe"] {
            XCTAssertTrue(
                WordEvidenceScorer.isVietnameseSyllableShape(word), word
            )
        }
        for word in ["Envy", "match", "max", "fame", "team"] {
            XCTAssertFalse(
                WordEvidenceScorer.isVietnameseSyllableShape(word), word
            )
        }
    }
}
