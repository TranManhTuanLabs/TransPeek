import XCTest

@testable import TransPeek

// Skeleton tests for the local TTS module: catalogue roster, temporary
// default, and the Pro gate staying locked by default.
final class LocalTTSEngineTests: XCTestCase {
    // The whole VieNeu v3 Turbo preset list ships: 23 voices.
    func testVieNeuCatalogueHas23Voices() {
        XCTAssertEqual(VieNeuVoiceCatalogue.voices.count, 23)
        XCTAssertEqual(Set(VieNeuVoiceCatalogue.voices.map(\.id)).count, 23)
    }

    // Temporary default is Minh Quân until Manh listens and changes it.
    func testVieNeuDefaultVoiceIsMinhQuan() {
        XCTAssertEqual(VieNeuVoiceCatalogue.defaultVoice.name, "Minh Quân")
    }

    // All three regions are represented in the roster.
    func testVieNeuCatalogueCoversThreeRegions() {
        let regions = Set(VieNeuVoiceCatalogue.voices.map(\.region))
        XCTAssertEqual(regions, [.north, .central, .south])
    }

    // Every catalogue voice has a preview clip to listen to.
    func testEveryVoiceHasPreviewAudio() {
        for voice in VieNeuVoiceCatalogue.voices {
            let data = VieNeuPreviewSamples.audioData(forVoice: voice.name)
            XCTAssertNotNil(data, voice.name)
            XCTAssertGreaterThan(data?.count ?? 0, 10_000, voice.name)
        }
    }

    // Sentence chunking keeps ranges for sentence-level highlight.
    @MainActor func testSentenceChunksCoverText() {
        let chunks = VieNeuTTSProvider.sentenceChunks("Câu một ở đây. Câu hai tiếp theo!")
        XCTAssertEqual(chunks.count, 2)
        XCTAssertEqual(chunks[0].range.location, 0)
        XCTAssertGreaterThan(chunks[1].range.location, 0)
    }

    // Local voices are Pro; this branch carries a dev/preview unlock
    // so Manh can test Speak before Pro exists.
    func testLocalVoiceGateDevPreviewUnlocked() {
        XCTAssertTrue(LocalTTSFeatureGate.devPreviewUnlocked)
        XCTAssertTrue(LocalTTSFeatureGate().canUseLocalVoice)
        XCTAssertTrue(LocalTTSFeatureGate(isProUnlocked: true).canUseLocalVoice)
    }
}
