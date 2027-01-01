import AVFoundation
import Defaults
import SwiftUI

final class AppleTTSProvider: TTSProvider, @unchecked Sendable {
    static let providerID = "apple"

    let id = providerID
    let displayName = "Apple TTS"
    let iconSystemName = "apple.logo"
    let isAvailable = true
    @MainActor var isConfigured: Bool { true }

    private let synthesizer = AVSpeechSynthesizer()

    @MainActor func speak(
        _ text: String,
        language: String,
        accent: TTSAccent,
        rate: Float
    ) async throws {
        let voiceLang = resolveVoiceLanguage(language: language, accent: accent)
        let utterance = AVSpeechUtterance(string: text)

        if let voice = preferredVoice(for: voiceLang) {
            utterance.voice = voice
        } else if let voice = bestVoice(for: voiceLang) {
            utterance.voice = voice
        } else if let voice = AVSpeechSynthesisVoice(language: voiceLang) {
            utterance.voice = voice
        }

        // Map rate 0.5–2.0 to AVSpeechUtterance rate range.
        // AVSpeechUtteranceDefaultSpeechRate is 0.5, min is 0.0, max is 1.0.
        let normalizedRate = AVSpeechUtteranceDefaultSpeechRate * rate
        utterance.rate = min(max(normalizedRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let delegate = SpeechDelegate(continuation: continuation)
            // Retain delegate until speech finishes
            objc_setAssociatedObject(self.synthesizer, &AssociatedKeys.delegate, delegate, .OBJC_ASSOCIATION_RETAIN)
            self.synthesizer.delegate = delegate
            self.synthesizer.speak(utterance)
        }
    }

    /// Speak the text and report each word's range as it is spoken
    /// (Manh 2026-11-21, Option B — natural reading): one continuous
    /// utterance, so there is no gap between words, and the delegate's
    /// `willSpeakRangeOfSpeechString` fires for each word about to be
    /// spoken. The range is in the utterance string's UTF-16 coordinates.
    /// The callback is main-actor-isolated, so the caller may update UI
    /// state directly. Still returns when the whole utterance finishes
    /// or is cancelled.
    @MainActor func speakWithWordTracking(
        _ text: String,
        language: String,
        accent: TTSAccent,
        rate: Float,
        onWordRange: @escaping @MainActor (NSRange) -> Void
    ) async throws {
        let voiceLang = resolveVoiceLanguage(language: language, accent: accent)
        let utterance = AVSpeechUtterance(string: text)

        if let voice = preferredVoice(for: voiceLang) {
            utterance.voice = voice
        } else if let voice = bestVoice(for: voiceLang) {
            utterance.voice = voice
        } else if let voice = AVSpeechSynthesisVoice(language: voiceLang) {
            utterance.voice = voice
        }

        // Map rate 0.5–2.0 to AVSpeechUtterance rate range.
        // AVSpeechUtteranceDefaultSpeechRate is 0.5, min is 0.0, max is 1.0.
        let normalizedRate = AVSpeechUtteranceDefaultSpeechRate * rate
        utterance.rate = min(max(normalizedRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let delegate = SpeechDelegate(continuation: continuation, onWordRange: onWordRange)
            // Retain delegate until speech finishes
            objc_setAssociatedObject(self.synthesizer, &AssociatedKeys.delegate, delegate, .OBJC_ASSOCIATION_RETAIN)
            self.synthesizer.delegate = delegate
            self.synthesizer.speak(utterance)
        }
    }

    /// Speak one utterance per segment, each with its own voice, as
    /// one continuous read (auto-switch Layer 2 — Manh 2026-12-01):
    /// ALL utterances are enqueued upfront, so the system prepares
    /// the next one while the current plays and the voice does not
    /// pause between segments (chaining via didFinish would add a
    /// gap). Segments are split at sentence boundaries by the
    /// caller, so each switch sounds like a natural sentence break.
    /// The callback reports (segmentIndex, range in that segment's
    /// text). Returns when the last utterance finishes or the read
    /// is cancelled (stop discards the queued utterances).
    @MainActor func speakSegmentsWithWordTracking(
        _ segments: [TTSSpeechSegment],
        accent: TTSAccent,
        onWordRange: @escaping @MainActor (Int, NSRange) -> Void
    ) async throws {
        guard !segments.isEmpty else { return }
        var utterances: [AVSpeechUtterance] = []
        for segment in segments {
            let voiceLang = resolveVoiceLanguage(language: segment.language, accent: accent)
            let utterance = AVSpeechUtterance(string: segment.text)

            if let voice = preferredVoice(for: voiceLang) {
                utterance.voice = voice
            } else if let voice = bestVoice(for: voiceLang) {
                utterance.voice = voice
            } else if let voice = AVSpeechSynthesisVoice(language: voiceLang) {
                utterance.voice = voice
            }

            // Map rate 0.5–2.0 to AVSpeechUtterance rate range (each
            // segment carries its own language's rate).
            let normalizedRate = AVSpeechUtteranceDefaultSpeechRate * segment.rate
            utterance.rate = min(max(normalizedRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
            // No added pause between segments — the gap is at least
            // pre + post delay, so both stay 0.
            utterance.preUtteranceDelay = 0
            utterance.postUtteranceDelay = 0
            utterances.append(utterance)
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let delegate = SegmentSpeechDelegate(utterances: utterances, onWordRange: onWordRange, continuation: continuation)
            // Retain delegate until speech finishes
            objc_setAssociatedObject(self.synthesizer, &AssociatedKeys.delegate, delegate, .OBJC_ASSOCIATION_RETAIN)
            self.synthesizer.delegate = delegate
            for utterance in utterances {
                self.synthesizer.speak(utterance)
            }
        }
    }

    @MainActor func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    @MainActor func makeSettingsView() -> AnyView {
        AnyView(
            Label(
                String(localized: "System built-in, no configuration needed."),
                systemImage: "checkmark.circle.fill"
            )
            .foregroundStyle(.green)
        )
    }

    // MARK: - Voice Selection

    private func resolveVoiceLanguage(language: String, accent: TTSAccent) -> String {
        if language == "en" {
            return accent == .british ? "en-GB" : "en-US"
        }
        let mapping: [String: String] = [
            "zh-Hans": "zh-CN",
            "zh-Hant": "zh-TW",
        ]
        return mapping[language] ?? language
    }

    /// User-chosen voice for English/Vietnamese (TransPeek Phase 1).
    /// Returns nil when no voice is stored for the language, or when the
    /// stored identifier no longer matches an installed voice — callers then
    /// fall back to the existing best-voice selection.
    private func preferredVoice(for voiceLang: String) -> AVSpeechSynthesisVoice? {
        let storedID: String
        switch voiceLang.lowercased().prefix(2) {
        case "en": storedID = Defaults[.ttsVoiceEN]
        case "vi": storedID = Defaults[.ttsVoiceVI]
        default: return nil
        }
        guard !storedID.isEmpty else { return nil }
        return AVSpeechSynthesisVoice.speechVoices().first { $0.identifier == storedID }
    }

    // Fresh voice lookup so newly downloaded voices work without restart.
    private func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let descriptors = AppleVoiceCatalog.descriptors(
            from: AVSpeechSynthesisVoice.speechVoices()
        )
        guard let best = AppleVoiceCatalog.bestDescriptor(
            in: descriptors,
            language: language
        ) else { return nil }
        return AVSpeechSynthesisVoice.speechVoices()
            .first { $0.identifier == best.identifier }
    }
}

// MARK: - Apple voice catalog

/// Pure voice-list rules shared by Settings and playback selection.
enum AppleVoiceCatalog {
    struct Descriptor: Equatable {
        let identifier: String
        let name: String
        let language: String
        let qualityRank: Int
        let isNovelty: Bool
    }

    // Convert Apple voices into testable descriptors.
    static func descriptors(from voices: [AVSpeechSynthesisVoice]) -> [Descriptor] {
        voices.map {
            Descriptor(
                identifier: $0.identifier,
                name: $0.name,
                language: $0.language,
                qualityRank: qualityRank($0.quality),
                isNovelty: $0.voiceTraits.contains(.isNoveltyVoice)
            )
        }
    }

    // Filter novelty voices and sort best quality first.
    static func sorted(_ descriptors: [Descriptor], languagePrefix: String) -> [Descriptor] {
        descriptors
            .filter {
                !$0.isNovelty
                    && $0.language.lowercased().hasPrefix(languagePrefix.lowercased())
            }
            .sorted {
                if $0.qualityRank != $1.qualityRank {
                    return $0.qualityRank > $1.qualityRank
                }
                if $0.name != $1.name { return $0.name < $1.name }
                return $0.language < $1.language
            }
    }

    // Prefer exact locale, then highest quality in the language family.
    static func bestDescriptor(in descriptors: [Descriptor], language: String) -> Descriptor? {
        let prefix = String(language.lowercased().prefix(2))
        let candidates = sorted(descriptors, languagePrefix: prefix)
        return candidates.first {
            $0.language.lowercased() == language.lowercased()
        } ?? candidates.first
    }

    // Label quality so same-name voices are distinguishable.
    static func displayName(for descriptor: Descriptor) -> String {
        let quality: String?
        switch descriptor.qualityRank {
        case 3: quality = "Premium"
        case 2: quality = "Enhanced"
        default: quality = nil
        }
        if let quality {
            return "\(descriptor.name) (\(descriptor.language), \(quality))"
        }
        return "\(descriptor.name) (\(descriptor.language))"
    }

    // Rank Apple voice quality for sorting and labels.
    private static func qualityRank(
        _ quality: AVSpeechSynthesisVoiceQuality
    ) -> Int {
        switch quality {
        case .premium: return 3
        case .enhanced: return 2
        case .default: return 1
        @unknown default: return 0
        }
    }
}

// MARK: - Speech Delegate

private enum AssociatedKeys {
    static var delegate: UInt8 = 0
}

private final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate, Sendable {
    private let continuation: CheckedContinuation<Void, Never>
    private let resumed = LockedAtomic(false)
    /// Called for each word about to be spoken, with its range in the
    /// utterance string. Nil for plain `speak` (no word tracking).
    /// Main-actor-isolated, so the caller may update UI state. The
    /// delegate itself is not main-actor-isolated, so the call hops to
    /// the main actor via a Task.
    private let onWordRange: (@MainActor (NSRange) -> Void)?

    init(continuation: CheckedContinuation<Void, Never>, onWordRange: (@MainActor (NSRange) -> Void)? = nil) {
        self.continuation = continuation
        self.onWordRange = onWordRange
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, didFinish _: AVSpeechUtterance) {
        resumeOnce()
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, didCancel _: AVSpeechUtterance) {
        resumeOnce()
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance _: AVSpeechUtterance) {
        guard let onWordRange else { return }
        // Hop to the main actor — the caller updates UI state here.
        // One small Task per word; the main actor runs them in order,
        // so the focus advances word by word as the voice speaks.
        Task { @MainActor in
            onWordRange(characterRange)
        }
    }

    private func resumeOnce() {
        if resumed.exchange(true) == false {
            continuation.resume()
        }
    }
}

/// Delegate for multi-segment speech: one utterance per language
/// segment, all queued upfront. Reports each word with its segment
/// index (the utterance tells which segment is speaking), and
/// resumes only when the LAST utterance finishes — utterances play
/// in queue order, so the last one finishing means the whole read
/// is done. A cancel resumes at once (stop discards the queue).
private final class SegmentSpeechDelegate: NSObject, AVSpeechSynthesizerDelegate, Sendable {
    private let continuation: CheckedContinuation<Void, Never>
    private let resumed = LockedAtomic(false)
    private let lastIndex: Int
    /// Segment index per utterance (ObjectIdentifier, since the
    /// delegate gets the utterance, not an index).
    private let indexByUtterance: [ObjectIdentifier: Int]
    /// Called for each word about to be spoken, with its segment
    /// index and its range in that segment's text. Main-actor
    /// isolated, so the caller may update UI state directly.
    private let onWordRange: (@MainActor (Int, NSRange) -> Void)?

    init(
        utterances: [AVSpeechUtterance],
        onWordRange: (@MainActor (Int, NSRange) -> Void)?,
        continuation: CheckedContinuation<Void, Never>
    ) {
        self.lastIndex = utterances.count - 1
        var indexByUtterance: [ObjectIdentifier: Int] = [:]
        for (index, utterance) in utterances.enumerated() {
            indexByUtterance[ObjectIdentifier(utterance)] = index
        }
        self.indexByUtterance = indexByUtterance
        self.onWordRange = onWordRange
        self.continuation = continuation
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if indexByUtterance[ObjectIdentifier(utterance)] == lastIndex {
            resumeOnce()
        }
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, didCancel _: AVSpeechUtterance) {
        resumeOnce()
    }

    func speechSynthesizer(_: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        guard let onWordRange,
              let index = indexByUtterance[ObjectIdentifier(utterance)] else { return }
        // Hop to the main actor — the caller updates UI state here.
        Task { @MainActor in
            onWordRange(index, characterRange)
        }
    }

    private func resumeOnce() {
        if resumed.exchange(true) == false {
            continuation.resume()
        }
    }
}

private final class LockedAtomic<T: Equatable>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()

    init(_ value: T) {
        self.value = value
    }

    func exchange(_ newValue: T) -> T {
        lock.lock()
        defer { lock.unlock() }
        let old = value
        value = newValue
        return old
    }
}
