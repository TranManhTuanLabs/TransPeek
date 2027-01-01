import Defaults
import Foundation

/// TTS driver (SwiftRead direction, step 2c — Manh 2026-11-29;
/// auto-switch Layer 2, step 3 — Manh 2026-12-01): the voice is the
/// clock. It speaks the text from the cursor word as one continuous
/// read — one utterance per language segment, so the voice switches
/// by segment — and reports each spoken word's token index, so the
/// player (and the reader) follow the voice word by word. Each
/// segment keeps its own language's speech rate. Single-language
/// text yields exactly one segment, so it behaves as before. Pause
/// stops the speech and keeps the token — resume starts a new read
/// from that exact word (the existing stop-and-restart model, now at
/// word precision instead of slide-start precision).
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
    // Fixed speech rate for this read (reminder profile); nil uses
    // the coordinator's per-language / global Read rate.
    private let rateOverride: Float?
    private let speak: @MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool
    private let detect: (String) -> DetectionResult
    // Candidate languages allowed to switch the voice.
    private let candidateLanguages: Set<String>?
    // Auto Switch toggle override for tests; nil reads Settings.
    private let autoSwitchEnabled: Bool?
    // Last candidate tiers used for segmenting, for diagnostics.
    private var lastCandidates: Set<String> = []
    private var lastCoreCandidates: Set<String> = []
    // Last sequence-scoring diagnostics, for the reading log.
    private var lastMargin: Double = 0
    private var lastWordEvidence: [String] = []
    private var lastFastTextUsed = false
    private var task: Task<Void, Never>?

    init(
        coordinator: TTSCoordinator,
        map: TokenIndexMap,
        language: String,
        rateOverride: Float? = nil,
        speak: (@MainActor ([TTSSpeechSegment], @escaping @MainActor (Int, NSRange) -> Void) async -> Bool)? = nil,
        detect: ((String) -> DetectionResult)? = nil,
        candidateLanguages: Set<String>? = nil,
        autoSwitchEnabled: Bool? = nil
    ) {
        self.coordinator = coordinator
        self.map = map
        self.language = language
        self.rateOverride = rateOverride
        // Default: the real coordinator. Tests inject a fake.
        self.speak = speak ?? { [coordinator] segments, onRange in
            await coordinator.speakContinuousSegments(segments, onWordRange: onRange)
        }
        // Closure, not a bare function reference: detectWithConfidence takes 3 args.
        self.detect = detect ?? { LanguageDetector.detectWithConfidence($0) }
        self.candidateLanguages = candidateLanguages
        self.autoSwitchEnabled = autoSwitchEnabled
    }

    /// Start speaking from `tokenIndex`. Stops any in-flight speech
    /// first — one voice at a time.
    func play(from tokenIndex: Int) {
        guard !map.tokens.isEmpty else { return }
        let clamped = min(max(tokenIndex, 0), map.tokens.count - 1)
        coordinator.stop()
        DiagnosticsLog.beginReadingSession()
        // Split into language segments from the cursor, then speak
        // them all as one read.
        let langSegments = languageSegments(from: clamped)
        let speechSegments = langSegments.map { segment in
            TTSSpeechSegment(
                text: (map.text as NSString).substring(with: segment.range),
                language: segment.language,
                rate: rateOverride ?? coordinator.effectiveRate(for: segment.language)
            )
        }
        let bases = langSegments.map { $0.range.location }
        // Log auto-switch segments and rates for diagnosis.
        DiagnosticsLog.logAutoSwitch(
            source: "reader",
            fallbackLanguage: language,
            candidates: lastCandidates,
            coreCandidates: lastCoreCandidates,
            segments: zip(langSegments, speechSegments).map { segment, speech in
                (
                    language: segment.language,
                    firstTokenIndex: segment.firstTokenIndex,
                    lastTokenIndex: segment.lastTokenIndex,
                    rate: Double(speech.rate),
                    text: speech.text
                )
            },
            margin: lastMargin,
            wordEvidence: lastWordEvidence,
            fastTextUsed: lastFastTextUsed
        )
        guard !speechSegments.isEmpty else {
            isPlaying = false
            onFinished?()
            return
        }
        isPlaying = true
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            let finished = await self.speak(speechSegments) { [weak self] index, range in
                guard let self, bases.indices.contains(index) else { return }
                // Shift the range back to the original text by the
                // segment's start, then map it to a token.
                if let token = self.tokenIndex(forUtteranceRange: range, baseLocation: bases[index]) {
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

    /// Pause: stop the speech, keep the token. Resume is a new
    /// read from the kept token (see `play`).
    func pause() {
        task?.cancel()
        task = nil
        coordinator.stop()
        isPlaying = false
    }

    /// Stop the speech.
    func stop() {
        task?.cancel()
        task = nil
        coordinator.stop()
        isPlaying = false
    }

    // MARK: - Segments (testable without speech)

    /// The language segments from `tokenIndex` onward (via
    /// `LanguageSegmenter` — one segment per run of same-language
    /// sentences, starting at the cursor word even mid-sentence).
    /// Single-language text yields exactly one segment.
    func languageSegments(from tokenIndex: Int) -> [LanguageSegmenter.Segment] {
        guard !map.tokens.isEmpty else { return [] }
        let clamped = min(max(tokenIndex, 0), map.tokens.count - 1)
        // Build the hybrid candidate set at read time.
        let enabled = autoSwitchEnabled ?? Defaults[.autoSwitchVoiceEnabled]
        let candidates = ListeningLanguages.effectiveCandidates(
            enabled: enabled,
            fallbackLanguage: language,
            candidates: candidateLanguages
                ?? ListeningLanguages.current(fallbackLanguage: language)
        )
        lastCandidates = candidates
        let core = enabled
            ? ListeningLanguages.currentCore(fallbackLanguage: language)
                .intersection(candidates)
            : candidates
        let segmentation = LanguageSegmenter.segmentation(
            for: map,
            from: clamped,
            fallbackLanguage: language,
            candidateLanguages: candidates,
            coreLanguages: core,
            fastText: enabled ? FastTextModelProvider.model() : nil,
            detect: detect
        )
        lastCoreCandidates = segmentation.coreLanguages
        lastMargin = segmentation.margin
        lastWordEvidence = segmentation.wordEvidence
        lastFastTextUsed = segmentation.fastTextUsed
        return segmentation.segments
    }

    /// Token index for a range the voice reported (in segment
    /// coordinates). Shifts it back to the original text by
    /// `baseLocation`, then takes the last token starting at or
    /// before it — never an exact match. Nil when the range starts
    /// before the first token.
    func tokenIndex(forUtteranceRange range: NSRange, baseLocation: Int) -> Int? {
        let original = NSRange(location: range.location + baseLocation, length: range.length)
        return map.tokenIndex(forSpeechRange: original)
    }
}
