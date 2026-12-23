import AVFoundation
import Foundation
import SwiftUI

// VieNeu local voice as a TTS provider (Manh 2026-12-21): Speak and
// the panel speakers use it when selected in Settings → Service.
// Synthesis runs in the user's local VieNeu server (OpenAI-compatible
// /v1/audio/speech, same pattern as Rapid-MLX/LM Studio); in-app ONNX
// synthesis is the later route in docs/FEATURES/SPEECH_ENGINE.md §3.
// One voice reads mixed Vietnamese–English text, so auto-switch
// segments are joined and spoken by the single chosen voice.
// System voices stay the default and the fallback: selecting this
// provider is opt-in, and a stopped server reports a clean error
// instead of speaking with the wrong voice.
@MainActor
final class VieNeuTTSProvider: NSObject, TTSProvider {
    let id = "vieneu-local"
    let displayName = "VieNeu Local (Pro preview)"
    let iconSystemName = "waveform"
    let isAvailable = true
    var isConfigured: Bool { true }

    // Player for the synthesized clip; replaced on every speak.
    private var player: AVAudioPlayer?
    // Resumes the waiting speak call when playback ends or stops.
    private var finishContinuation: CheckedContinuation<Void, Never>?

    // Server base URL, editable in this provider's settings.
    static var serverBaseURL: String {
        get { UserDefaults.standard.string(forKey: "transpeek_vieNeuServerURL") ?? "http://localhost:8000/v1" }
        set { UserDefaults.standard.set(newValue, forKey: "transpeek_vieNeuServerURL") }
    }

    // Chosen preset voice, shared with the Settings preview picker.
    static var selectedVoiceName: String {
        get { UserDefaults.standard.string(forKey: "transpeek_localTTSVoice") ?? VieNeuVoiceCatalogue.defaultVoice.name }
        set { UserDefaults.standard.set(newValue, forKey: "transpeek_localTTSVoice") }
    }

    // Speaks one text through the local VieNeu server.
    func speak(_ text: String, language: String, accent: TTSAccent, rate: Float) async throws {
        let data = try await synthesize(text)
        try await play(data)
    }

    // One local voice reads the mixed text: auto-switch segments are
    // not voice-switched. Highlight timing is per sentence chunk
    // (the engine reports no word timing): each sentence is
    // synthesized and played in turn, reporting its range first so
    // Read/Speak highlight follows sentence by sentence.
    func speakSegmentsWithWordTracking(
        _ segments: [TTSSpeechSegment],
        accent: TTSAccent,
        onWordRange: @escaping @MainActor (Int, NSRange) -> Void
    ) async throws {
        for (index, segment) in segments.enumerated() {
            for chunk in Self.sentenceChunks(segment.text) {
                guard !Task.isCancelled else { return }
                onWordRange(index, chunk.range)
                let data = try await synthesize(chunk.text)
                try await play(data)
            }
        }
    }

    // Splits text into sentence chunks with UTF-16 ranges, keeping
    // the range mapping the caller uses for highlight.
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

    // Stops playback and releases the waiting speak call.
    func stop() {
        player?.stop()
        player = nil
        finishContinuation?.resume()
        finishContinuation = nil
    }

    // Provider settings: server URL plus how to start the server.
    func makeSettingsView() -> AnyView {
        AnyView(VieNeuProviderSettingsView())
    }

    // Requests WAV audio from the local server for the chosen voice.
    private func synthesize(_ text: String) async throws -> Data {
        // Paid gate: local voice Speak/Read needs Pro, or the Paid
        // features test toggle ON while testing (preview stays free).
        guard LocalTTSFeatureGate().canUseLocalVoice else {
            throw TTSError.networkError("Local voice is a paid feature. Turn on Paid features (test) in Settings to test it.")
        }
        guard let url = URL(string: Self.serverBaseURL + "/audio/speech") else {
            throw TTSError.networkError("VieNeu server URL is invalid: \(Self.serverBaseURL)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120
        let body: [String: String] = [
            "model": "vieneu-v3-turbo",
            "voice": Self.selectedVoiceName,
            "input": text,
            "response_format": "wav",
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw TTSError.networkError(
                "VieNeu server not running at \(Self.serverBaseURL). Start it with: uv run python -m apps.openai_speech"
            )
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw TTSError.networkError("VieNeu server error (HTTP \(http.statusCode)) at \(Self.serverBaseURL)")
        }
        return data
    }

    // Plays synthesized audio and returns when it ends or is stopped.
    private func play(_ data: Data) async throws {
        stop()
        let newPlayer: AVAudioPlayer
        do {
            newPlayer = try AVAudioPlayer(data: data)
        } catch {
            throw TTSError.playbackFailed("VieNeu audio could not be played")
        }
        player = newPlayer
        newPlayer.delegate = self
        newPlayer.play()
        await withCheckedContinuation { continuation in
            finishContinuation = continuation
        }
    }
}

// Playback-finished callback releasing the waiting speak call.
extension VieNeuTTSProvider: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            finishContinuation?.resume()
            finishContinuation = nil
        }
    }
}

// Settings rows for the VieNeu provider: server URL and start hint.
private struct VieNeuProviderSettingsView: View {
    // Editable server base URL, saved on change.
    @State private var serverURL = VieNeuTTSProvider.serverBaseURL

    var body: some View {
        TextField("VieNeu server URL", text: $serverURL)
            .onChange(of: serverURL) { _, value in
                VieNeuTTSProvider.serverBaseURL = value
            }
        Text("Runs on your Mac: clone pnnbao97/VieNeu-TTS, then uv sync and uv run python -m apps.openai_speech. Pick the voice in Local voice (Pro) below.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
