import XCTest
@testable import TransPeek

final class AppleVoiceCatalogTests: XCTestCase {
    // Novelty voices stay out and quality sorts best first.
    func testSortedFiltersNoveltyAndSortsQuality() {
        let voices = [
            descriptor("default", "Samantha", "en-US", 1),
            descriptor("novelty", "Whisper", "en-US", 3, novelty: true),
            descriptor("enhanced", "Ava", "en-US", 2),
            descriptor("premium", "Ava", "en-US", 3),
            descriptor("vietnamese", "Linh", "vi-VN", 3),
        ]
        XCTAssertEqual(
            AppleVoiceCatalog.sorted(voices, languagePrefix: "en").map(\.identifier),
            ["premium", "enhanced", "default"]
        )
    }

    // Quality labels distinguish same-name installed voices.
    func testDisplayNameShowsQuality() {
        XCTAssertEqual(
            AppleVoiceCatalog.displayName(
                for: descriptor("premium", "Ava", "en-US", 3)
            ),
            "Ava (en-US, Premium)"
        )
        XCTAssertEqual(
            AppleVoiceCatalog.displayName(
                for: descriptor("default", "Linh", "vi-VN", 1)
            ),
            "Linh (vi-VN)"
        )
    }

    // Best available prefers exact locale before other locales.
    func testBestDescriptorPrefersExactLocale() {
        let voices = [
            descriptor("gb-premium", "Serena", "en-GB", 3),
            descriptor("us-enhanced", "Ava", "en-US", 2),
        ]
        XCTAssertEqual(
            AppleVoiceCatalog.bestDescriptor(in: voices, language: "en-US")?.identifier,
            "us-enhanced"
        )
    }

    // Build compact catalog fixtures for the sorting rules.
    private func descriptor(
        _ identifier: String,
        _ name: String,
        _ language: String,
        _ qualityRank: Int,
        novelty: Bool = false
    ) -> AppleVoiceCatalog.Descriptor {
        .init(
            identifier: identifier,
            name: name,
            language: language,
            qualityRank: qualityRank,
            isNovelty: novelty
        )
    }
}
