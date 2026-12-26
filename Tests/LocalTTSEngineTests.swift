import XCTest

@testable import TransPeek

// Purpose: Nano catalogue, model manifest, chunking, WAV and Paid gate tests.
final class LocalTTSEngineTests: XCTestCase {
    // Purpose: full Nano roster ships with unique ids.
    func testVieNeuCatalogueHas11Voices() {
        XCTAssertEqual(VieNeuVoiceCatalogue.voices.count, 11)
        XCTAssertEqual(Set(VieNeuVoiceCatalogue.voices.map(\.id)).count, 11)
    }

    // Purpose: Hữu Quân is default; only Hữu Quân + Mỹ Duyên speak.
    func testVieNeuDefaultAndEnabledVoices() {
        XCTAssertEqual(VieNeuVoiceCatalogue.defaultVoice.id, "huu_quan")
        XCTAssertEqual(Set(VieNeuVoiceCatalogue.enabledVoices.map(\.id)), ["huu_quan", "my_duyen"])
        XCTAssertEqual(VieNeuVoiceCatalogue.resolveEnabled("minh_quan").id, "huu_quan")
        XCTAssertEqual(VieNeuVoiceCatalogue.resolveEnabled("Mỹ Duyên").id, "my_duyen")
    }

    // Purpose: model manifest is data-only, pinned and complete.
    func testModelManifestPinnedDataOnly() {
        XCTAssertEqual(VieNeuModelManager.files.count, 8)
        XCTAssertTrue(VieNeuModelManager.files.allSatisfy { $0.size > 0 && !$0.hash.isEmpty })
        XCTAssertFalse(VieNeuModelManager.files.contains { $0.name.hasSuffix(".dylib") || $0.name.hasSuffix(".dll") })
        XCTAssertGreaterThan(VieNeuModelManager.files.reduce(0) { $0 + $1.size }, 340_000_000)
    }

    // Purpose: sentence chunking keeps ranges for sentence highlight.
    @MainActor func testSentenceChunksCoverText() {
        let chunks = VieNeuTTSProvider.sentenceChunks("Câu một ở đây. Câu hai tiếp theo!")
        XCTAssertEqual(chunks.count, 2)
        XCTAssertEqual(chunks[0].range.location, 0)
        XCTAssertGreaterThan(chunks[1].range.location, 0)
    }

    // Purpose: Nano chunks never exceed the 140-character training limit.
    func testNanoChunksRespectLimit() {
        let text = Array(repeating: "xin chào thế giới", count: 30).joined(separator: " ")
        XCTAssertTrue(VieNeuNanoEngine.chunks(text).allSatisfy { $0.count <= 140 })
    }

    // Purpose: WAV output is 24 kHz 16-bit PCM.
    func testWavHeader() {
        let data = VieNeuNanoEngine.wavData(samples: [0, 0.5, -0.5])
        XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertEqual(data.count, 44 + 6)
    }

    // Purpose: model status wording is honest and shared with Windows.
    func testEngineStatusLabels() {
        XCTAssertTrue(VieNeuEngineStatus.notInstalled.label.hasPrefix("Not installed"))
        XCTAssertTrue(VieNeuEngineStatus.downloading(percent: 42).label.contains("42%"))
        XCTAssertTrue(VieNeuEngineStatus.ready.label.hasPrefix("Ready (Done)"))
        XCTAssertTrue(VieNeuEngineStatus.error("x").label.hasPrefix("Error"))
    }

    // Purpose: Paid toggle OFF locks, ON tests as paid, Pro unlocks.
    func testLocalVoiceGatePaidFeaturesTestToggle() {
        XCTAssertFalse(LocalTTSFeatureGate(paidFeaturesTestUnlocked: false).canUseLocalVoice)
        XCTAssertTrue(LocalTTSFeatureGate(paidFeaturesTestUnlocked: true).canUseLocalVoice)
        XCTAssertTrue(LocalTTSFeatureGate(isProUnlocked: true, paidFeaturesTestUnlocked: false).canUseLocalVoice)
    }
}
