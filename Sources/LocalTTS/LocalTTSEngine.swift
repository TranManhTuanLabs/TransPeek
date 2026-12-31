import Foundation

// Purpose: local TTS module boundary; VieNeu Nano is the first engine.
struct LocalTTSVoice: Identifiable, Equatable, Sendable {
    // Purpose: voice region shown in Settings.
    enum Region: String, Equatable, Sendable { case north, central, south }
    // Purpose: voice sex shown in Settings.
    enum Sex: String, Equatable, Sendable { case female, male }
    // Purpose: reading character baked into the preset.
    enum Character: String, Equatable, Sendable { case natural, news, storytelling }

    let id: String
    let name: String
    let region: Region
    let sex: Sex
    let character: Character
    // Purpose: only enabled voices may run Speak/Read this round.
    let isEnabledForSpeak: Bool
}

// Purpose: common shape for later local engines behind the same provider.
protocol LocalTTSEngine: Sendable {
    var id: String { get }
    var displayName: String { get }
    var modelVersion: String { get }
    var voices: [LocalTTSVoice] { get }
    var defaultVoice: LocalTTSVoice { get }
}

// Purpose: Paid gate for local voices; preview stays available while locked.
struct LocalTTSFeatureGate: Equatable, Sendable {
    var isProUnlocked: Bool = false
    var paidFeaturesTestUnlocked: Bool = PaidFeaturesTest.isUnlockedForTesting
    var canUseLocalVoice: Bool { isProUnlocked || paidFeaturesTestUnlocked }
}
