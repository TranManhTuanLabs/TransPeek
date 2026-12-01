import Foundation

/// TTS driver (SwiftRead direction, step 2c — Manh 2026-11-29):
/// the voice is the clock. It speaks the text from the cursor word
/// as ONE continuous utterance and reports each spoken word's token
/// index, so the player (and the reader) follow the voice word by
/// word. The utterance is the original text from the cursor word
/// onward (spacing and punctuation preserved, so the voice pauses
/// naturally); each spoken range is mapped back to a token through
/// the map, never by exact match. Pause stops the utterance and
/// keeps the token — resume starts a new utterance from that exact
/// word (the existing stop-and-restart model, now at word precision
/// instead of slide-start precision). Nothing in the app uses it
/// yet — the ViewModel wiring comes in a later step.
///
/// The `speak` closure is the speech call (default: the real
/// coordinator). Tests inject a fake so no real audio is spoken.
@MainActor
final class TTSDriver: WordPlayerDriver {
    var isPlaying: Bool = false
    var onAdvance: (@MainActor (Int) -> Void)?
    var onFinished: (@MainActor () -> Void)?

    private let coordinator: TTSCoordinator
    private let map: TokenIndexMap
    private let language: String
    private let speak: @MainActor (String, String, @escaping @MainActor (NSRange) -> Void) async -> Bool
    private var task: Task<Void, Never>?
    /// UTF-16 offset of the utterance start in the original text
    /// (the cursor word's location) — spoken ranges are shifted
    /// back by this to map into the map's coordinates.
    private var baseLocation: Int = 0

    init(
        coordinator: TTSCoordinator,
        map: TokenIndexMap,
        language: String,
        speak: (@MainActor (String, String, @escaping @MainActor (NSRange) -> Void) async -> Bool)? = nil
    ) {
        self.coordinator = coordinator
        self.map = map
        self.language = language
        // Default: the real coordinator. Tests inject a fake.
        self.speak = speak ?? { [coordinator] text, lang, onRange in
            await coordinator.speakContinuous(text, language: lang, onWordRange: onRange)
        }
    }

    /// Start speaking from `tokenIndex` (a new utterance from that
    /// exact word). Stops any in-flight utterance first — one voice
    /// at a time.
    func play(from tokenIndex: Int) {
        guard !map.tokens.isEmpty else { return }
        let clamped = min(max(tokenIndex, 0), map.tokens.count - 1)
        coordinator.stop()
        baseLocation = map.tokens[clamped].range.location
        isPlaying = true
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            let utteranceText = self.utteranceText(from: clamped)
            guard !utteranceText.isEmpty else {
                self.isPlaying = false
                self.onFinished?()
                return
            }
            let base = self.baseLocation
            let finished = await self.speak(utteranceText, self.language) { [weak self] range in
                guard let self else { return }
                if let token = self.tokenIndex(forUtteranceRange: range, baseLocation: base) {
                    self.onAdvance?(token)
                }
            }
            guard !Task.isCancelled else { return }
            // Finished on its own (or cut short by something else):
            // the driver stops. The player keeps the last reported
            // token as the cursor.
            self.isPlaying = false
            _ = finished
            self.onFinished?()
        }
    }

    /// Pause: stop the utterance, keep the token. Resume is a new
    /// utterance from the kept token (see `play`).
    func pause() {
        task?.cancel()
        task = nil
        coordinator.stop()
        isPlaying = false
    }

    /// Stop the utterance.
    func stop() {
        task?.cancel()
        task = nil
        coordinator.stop()
        isPlaying = false
    }

    // MARK: - Mapping (testable without speech)

    /// The utterance: the original text from the word at
    /// `tokenIndex` onward (spacing and punctuation preserved).
    func utteranceText(from tokenIndex: Int) -> String {
        guard map.tokens.indices.contains(tokenIndex) else { return "" }
        let location = map.tokens[tokenIndex].range.location
        return (map.text as NSString).substring(from: location)
    }

    /// Token index for a range the voice reported (in utterance
    /// coordinates). Shifts it back to the original text by
    /// `baseLocation`, then takes the last token starting at or
    /// before it — never an exact match. Nil when the range starts
    /// before the first token.
    func tokenIndex(forUtteranceRange range: NSRange, baseLocation: Int) -> Int? {
        let original = NSRange(location: range.location + baseLocation, length: range.length)
        return map.tokenIndex(forSpeechRange: original)
    }
}
