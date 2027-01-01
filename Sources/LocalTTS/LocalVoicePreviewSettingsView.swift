import AVFoundation
import SwiftUI

// Purpose: Nano voice picker, preview, model download and version rows.
struct LocalVoicePreviewSettingsView: View {
    @ObservedObject private var manager = VieNeuModelManager.shared
    // Purpose: picker selection includes preview-only voices.
    @State private var selectedVoiceId = VieNeuTTSProvider.selectedVoiceId
    @State private var player: AVAudioPlayer?
    @State private var isPlaying = false
    @State private var previewStatus = ""

    var body: some View {
        // Purpose: full 11-voice picker; preview-only voices never save.
        Picker("Local voice", selection: $selectedVoiceId) {
            ForEach(VieNeuVoiceCatalogue.voices) { voice in
                Text(voice.isEnabledForSpeak ? voice.name : "\(voice.name) (preview only)")
                    .tag(voice.id)
            }
        }
        .onChange(of: selectedVoiceId) { _, id in
            stop()
            let voice = VieNeuVoiceCatalogue.resolve(id)
            if voice.isEnabledForSpeak {
                VieNeuTTSProvider.selectedVoiceId = id
                previewStatus = ""
            } else {
                let speak = VieNeuVoiceCatalogue.resolveEnabled(VieNeuTTSProvider.selectedVoiceId)
                previewStatus = "\(voice.name) is preview-only; Speak keeps \(speak.name)."
            }
        }

        // Purpose: preview locally after download, official sample before.
        HStack {
            Button(isPlaying ? "Stop sample" : "Play sample") {
                isPlaying ? stop() : play()
            }
            Text(previewStatus.isEmpty
                 ? "Preview — \(VieNeuPreviewSamples.sampleText(for: selectedVoice))"
                 : previewStatus)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }

        // Purpose: model state, download/remove and real percent.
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

        // Purpose: embedded-component version and official link.
        HStack {
            Text("Local voice (Pro) — VieNeu \(VieNeuVoiceCatalogue.modelVersion), ONNX Runtime 1.23.2, sea-g2p 0.13.0.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Link("Official model", destination: VieNeuVoiceCatalogue.officialURL)
                .font(.caption)
        }
    }

    // Purpose: currently picked catalogue voice.
    private var selectedVoice: LocalTTSVoice { VieNeuVoiceCatalogue.resolve(selectedVoiceId) }

    // Purpose: play local synthesis or the official online sample.
    private func play() {
        let voice = selectedVoice
        previewStatus = "Preparing \(voice.name) preview..."
        Task { @MainActor in
            let audio: Data?
            let source: String
            if VieNeuModelManager.isDownloaded {
                do {
                    audio = try await VieNeuNanoEngine.shared.synthesizeWAV(
                        text: VieNeuPreviewSamples.sampleText(for: voice), voice: voice)
                    source = "locally"
                } catch {
                    // Purpose: local failure falls back to the official
                    // sample and says why, never a silent dead button.
                    audio = await VieNeuPreviewSamples.fetchOfficialSample(voice: voice)
                    source = "official online sample — local preview failed: \(error.localizedDescription)"
                }
            } else {
                audio = await VieNeuPreviewSamples.fetchOfficialSample(voice: voice)
                source = "official online sample — download the model to use this voice offline"
            }
            guard let audio, let newPlayer = try? AVAudioPlayer(data: audio) else {
                previewStatus = "Could not load the preview. Check your connection, or download the model."
                return
            }
            player = newPlayer
            newPlayer.play()
            isPlaying = true
            previewStatus = "Playing \(voice.name) preview (\(source))."
            try? await Task.sleep(for: .seconds(newPlayer.duration + 0.2))
            if player === newPlayer { isPlaying = false }
        }
    }

    // Purpose: stop preview without touching Read/Speak.
    private func stop() {
        player?.stop()
        player = nil
        isPlaying = false
    }
}
