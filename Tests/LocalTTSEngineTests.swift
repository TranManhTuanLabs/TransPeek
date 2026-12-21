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

    // Local voices are Pro: locked by default, open only when unlocked.
    func testLocalVoiceGateLockedByDefault() {
        XCTAssertFalse(LocalTTSFeatureGate().canUseLocalVoice)
        XCTAssertTrue(LocalTTSFeatureGate(isProUnlocked: true).canUseLocalVoice)
    }
}
