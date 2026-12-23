import Foundation

// Local TTS engine module (Manh 2026-12-21): a separate module with a
// light connection to the rest of the app. Preview clips are bundled
// and Speak/Read call the local VieNeu server; in-app model download
// and synthesis are the later route. The system-voice path stays the
// default and fallback. Spec: docs/FEATURES/SPEECH_ENGINE.md §3.

// One preset voice offered by a local engine.
struct LocalTTSVoice: Identifiable, Equatable, Sendable {
    // Region the voice speaks with.
    enum Region: String, Equatable, Sendable {
        case north, central, south
    }

    // Voice sex, for the picker grouping later.
    enum Sex: String, Equatable, Sendable {
        case female, male
    }

    // Reading character baked into the preset.
    enum Character: String, Equatable, Sendable {
        case natural, news, storytelling
    }

    let id: String
    let name: String
    let region: Region
    let sex: Sex
    let character: Character
}

// Common interface every local engine implements, VieNeu first and
// later models behind the same shape so Read/Speak never change.
protocol LocalTTSEngine: Sendable {
    // Stable engine identifier, e.g. "vieneu-v3-turbo".
    var id: String { get }
    // Name shown in Settings.
    var displayName: String { get }
    // Pinned model/SDK version the catalogue was taken from.
    var modelVersion: String { get }
    // All preset voices this engine ships.
    var voices: [LocalTTSVoice] { get }
    // Voice used until the user picks another.
    var defaultVoice: LocalTTSVoice { get }
}

// Pro gate for local voices, locked from the start: free keeps the
// full system voices, local one-voice reading and voice choice are Pro.
struct LocalTTSFeatureGate: Equatable, Sendable {
    // Whether Pro is unlocked for this install; locked by default.
    var isProUnlocked: Bool = false

    // Paid features test toggle (Manh 2026-12-23): ON behaves as
    // unlocked for testing, OFF is the free experience. This
    // replaces the branch dev/preview unlock; Pro purchase will
    // drive isProUnlocked later.
    var paidFeaturesTestUnlocked: Bool = PaidFeaturesTest.isUnlockedForTesting

    // Local engine use requires Pro or the Paid features test toggle.
    var canUseLocalVoice: Bool { isProUnlocked || paidFeaturesTestUnlocked }
}
