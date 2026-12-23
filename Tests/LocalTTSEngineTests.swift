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

    // Engine status mapping: no answer means Not installed, shared
    // state wording with Windows, never a faked download percent.
    func testEngineStatusNotInstalledWhenServerUnreachable() {
        let status = VieNeuEngineStatus.from(httpStatus: nil, data: nil, transportFailed: true)
        XCTAssertEqual(status, .notInstalled)
        XCTAssertTrue(status.label.hasPrefix("Not installed"))
    }

    // A 200 /models answer is Ready (Done) with the reported model.
    func testEngineStatusReadyWithModelInfo() {
        let data = Data(#"{"data":[{"id":"vieneu-v3-turbo"}]}"#.utf8)
        let status = VieNeuEngineStatus.from(httpStatus: 200, data: data, transportFailed: false)
        XCTAssertEqual(status, .ready(modelInfo: "vieneu-v3-turbo"))
        XCTAssertTrue(status.label.hasPrefix("Ready (Done)"))
    }

    // A 200 without a model list is still Ready, no invented info.
    func testEngineStatusReadyWithoutModelInfo() {
        let status = VieNeuEngineStatus.from(httpStatus: 200, data: Data("{}".utf8), transportFailed: false)
        XCTAssertEqual(status, .ready(modelInfo: nil))
        XCTAssertEqual(status.label, "Ready (Done)")
    }

    // An HTTP error answer is Error with the code, Retry re-checks.
    func testEngineStatusErrorOnHTTPFailure() {
        let status = VieNeuEngineStatus.from(httpStatus: 500, data: nil, transportFailed: false)
        XCTAssertEqual(status, .error("VieNeu server answered HTTP 500"))
        XCTAssertTrue(status.label.hasPrefix("Error"))
    }

    // Checking is its own state while the health check runs.
    func testEngineStatusCheckingLabel() {
        XCTAssertTrue(VieNeuEngineStatus.checking.label.hasPrefix("Checking"))
    }

    // Models endpoint joins the base URL, trailing slash trimmed.
    func testEngineStatusModelsURL() {
        XCTAssertEqual(
            VieNeuEngineStatus.modelsURL(baseURL: "http://localhost:8000/v1")?.absoluteString,
            "http://localhost:8000/v1/models"
        )
        XCTAssertEqual(
            VieNeuEngineStatus.modelsURL(baseURL: "http://localhost:8000/v1/")?.absoluteString,
            "http://localhost:8000/v1/models"
        )
    }

    // Local voices are Pro; the Paid features test toggle replaces
    // the branch dev unlock: OFF is free/locked, ON tests as paid.
    func testLocalVoiceGatePaidFeaturesTestToggle() {
        XCTAssertFalse(LocalTTSFeatureGate(paidFeaturesTestUnlocked: false).canUseLocalVoice)
        XCTAssertTrue(LocalTTSFeatureGate(paidFeaturesTestUnlocked: true).canUseLocalVoice)
        XCTAssertTrue(LocalTTSFeatureGate(isProUnlocked: true, paidFeaturesTestUnlocked: false).canUseLocalVoice)
    }
}
