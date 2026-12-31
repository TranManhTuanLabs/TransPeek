import AVFoundation
import Foundation
import SwiftUI

// Purpose: VieNeu Nano as a TTS provider using the existing player path.
@MainActor
final class VieNeuTTSProvider: NSObject, TTSProvider {
    let id = "vieneu-local"
    let displayName = "VieNeu Local (Pro)"
    let iconSystemName = "waveform"
    let isAvailable = true
    var isConfigured: Bool { VieNeuModelManager.isDownloaded }

    // Purpose: player for the current synthesized sentence.
    private var player: AVAudioPlayer?
    // Purpose: resumes the waiting speak call when playback ends/stops.
    private var finishContinuation: CheckedContinuation<Void, Never>?
    // Purpose: stop generation checked between and after synthesis chunks.
    private var generation = 0

    // Purpose: selected enabled voice id, migrating stale Turbo names.
    static var selectedVoiceId: String {
        get {
            let stored = UserDefaults.standard.string(forKey: "transpeek_localTTSVoice")
            return VieNeuVoiceCatalogue.resolveEnabled(stored).id
        }
        set {
            UserDefaults.standard.set(
                VieNeuVoiceCatalogue.resolveEnabled(newValue).id,
                forKey: "transpeek_localTTSVoice")
        }
    }

    // Purpose: speak one text with the selected enabled Nano voice.
    func speak(_ text: String, language: String, accent: TTSAccent, rate: Float) async throws {
        try checkGate()
        let voice = VieNeuVoiceCatalogue.resolveEnabled(Self.selectedVoiceId)
        let data = try await VieNeuNanoEngine.shared.synthesizeWAV(text: text, voice: voice)
        try await play(data, rate: rate)
    }

    // Purpose: single-text path with sentence highlight.
    func speakWithWordTracking(
        _ text: String, language: String, accent: TTSAccent, rate: Float,
        onWordRange: @escaping @MainActor (NSRange) -> Void
    ) async throws {
        let segment = TTSSpeechSegment(text: text, language: language, rate: rate)
        try await speakSegmentsWithWordTracking([segment], accent: accent) { _, range in
            onWordRange(range)
        }
    }

    // Purpose: one Nano voice reads mixed text; highlight follows sentences.
    func speakSegmentsWithWordTracking(
        _ segments: [TTSSpeechSegment],
        accent: TTSAccent,
        onWordRange: @escaping @MainActor (Int, NSRange) -> Void
    ) async throws {
        try checkGate()
        let voice = VieNeuVoiceCatalogue.resolveEnabled(Self.selectedVoiceId)
        let runGeneration = generation
        // Purpose: flatten segments into sentence jobs with highlight ranges.
        var jobs: [(segment: Int, text: String, range: NSRange, rate: Float)] = []
        for (index, segment) in segments.enumerated() {
            for chunk in Self.sentenceChunks(segment.text) {
                jobs.append((index, chunk.text, chunk.range, segment.rate))
            }
        }
        // Purpose: prefetch next sentence while the current one plays.
        var nextData: Data?
        for (position, job) in jobs.enumerated() {
            guard !Task.isCancelled, generation == runGeneration else { return }
            let data: Data
            if let prefetched = nextData {
                data = prefetched
                nextData = nil
            } else {
                data = try await VieNeuNanoEngine.shared.synthesizeWAV(text: job.text, voice: voice)
            }
            guard !Task.isCancelled, generation == runGeneration else { return }
            onWordRange(job.segment, job.range)
            let following = position + 1 < jobs.count ? jobs[position + 1] : nil
            let prefetch = following.map { next in
                Task { try? await VieNeuNanoEngine.shared.synthesizeWAV(text: next.text, voice: voice) }
            }
            try await play(data, rate: job.rate)
            if let prefetch { nextData = await prefetch.value }
        }
    }

    // Purpose: sentence chunks with UTF-16 ranges for highlight.
    static func sentenceChunks(_ text: String) -> [(text: String, range: NSRange)] {
        var chunks: [(String, NSRange)] = []
        let nsText = text as NSString
        nsText.enumerateSubstrings(
            in: NSRange(location: 0, length: nsText.length),
            options: [.bySentences, .substringNotRequired]
        ) { _, range, _, _ in
            let piece = nsText.substring(with: range)
            if !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                chunks.append((piece, range))
            }
        }
        return chunks.isEmpty && !text.isEmpty
            ? [(text, NSRange(location: 0, length: nsText.length))]
            : chunks
    }

    // Purpose: stop playback and invalidate in-flight synthesis results.
    func stop() {
        generation += 1
        player?.stop()
        player = nil
        finishContinuation?.resume()
        finishContinuation = nil
    }

    // Purpose: provider settings show model state and download controls.
    func makeSettingsView() -> AnyView {
        AnyView(VieNeuProviderSettingsView())
    }

    // Purpose: Paid gate; locked use falls back to system voice upstream.
    private func checkGate() throws {
        guard LocalTTSFeatureGate().canUseLocalVoice else {
            throw TTSError.networkError("Local voice is a paid feature")
        }
    }

    // Purpose: play WAV data at the requested rate until ended/stopped.
    private func play(_ data: Data, rate: Float) async throws {
        player?.stop()
        finishContinuation?.resume()
        finishContinuation = nil
        let newPlayer: AVAudioPlayer
        do {
            newPlayer = try AVAudioPlayer(data: data)
        } catch {
            throw TTSError.playbackFailed("VieNeu audio could not be played")
        }
        player = newPlayer
        newPlayer.delegate = self
        newPlayer.enableRate = true
        newPlayer.rate = min(2.0, max(0.5, rate))
        newPlayer.prepareToPlay()
        newPlayer.play()
        await withCheckedContinuation { continuation in
            finishContinuation = continuation
        }
    }
}

// Purpose: playback-finished callback releasing the waiting speak call.
extension VieNeuTTSProvider: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            finishContinuation?.resume()
            finishContinuation = nil
        }
    }
}

// Purpose: model status/download rows under the Service picker.
private struct VieNeuProviderSettingsView: View {
    @ObservedObject private var manager = VieNeuModelManager.shared

    var body: some View {
        HStack {
            Image(systemName: manager.status.iconSystemName)
            Text(manager.status.label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if manager.status == .ready {
                Button("Remove") { manager.remove() }
            } else if case .downloading = manager.status {
                ProgressView().controlSize(.small)
            } else {
                Button("Download model") { manager.download() }
            }
        }
        .task { manager.refreshStatus() }
        Text("VieNeu \(VieNeuVoiceCatalogue.modelVersion) runs in the app. The model downloads once; Speak never downloads by surprise.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
