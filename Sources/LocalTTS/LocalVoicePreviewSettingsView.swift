import AVFoundation
import SwiftUI

// Settings preview for local voices (Manh 2026-12-21): hear each
// VieNeu preset read one fixed mixed Vietnamese–English sample and
// pick the default by ear, before any synthesis is wired into
// Read/Speak. Preview audio was generated offline with the pinned
// VieNeu SDK and is labelled preview; it is not in-app synthesis.
// Listening is allowed while locked so the voices can be judged;
// using a local voice in Read/Speak stays Pro. Spec:
// docs/FEATURES/SPEECH_ENGINE.md §3.
struct LocalVoicePreviewSettingsView: View {
    // Voice currently chosen in the picker; starts at the temporary
    // default Minh Quân.
    @State private var selectedVoiceName = VieNeuTTSProvider.selectedVoiceName
    // Player for the preview clip; replaced on every Play.
    @State private var player: AVAudioPlayer?
    // Whether a preview clip is playing right now.
    @State private var isPlaying = false

    var body: some View {
        // Voice picker grouped by region, North then Central then South.
        Picker("Local voice", selection: $selectedVoiceName) {
            ForEach([LocalTTSVoice.Region.north, .central, .south], id: \.self) { region in
                Section(regionLabel(region)) {
                    ForEach(voices(in: region)) { voice in
                        Text(voice.name).tag(voice.name)
                    }
                }
            }
        }
        .onChange(of: selectedVoiceName) { _, name in
            // The picker choice is also the Speak voice.
            VieNeuTTSProvider.selectedVoiceName = name
            stop()
        }

        // Play/stop the fixed mixed sample in the chosen voice.
        HStack {
            Button(isPlaying ? "Stop sample" : "Play sample") {
                isPlaying ? stop() : play()
            }
            Text("Preview — \(VieNeuPreviewSamples.sampleText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }

        // Honest status: preview only, synthesis not wired yet.
        Text("Local voice (Pro) — preview only. VieNeu v3 Turbo, SDK \(VieNeuVoiceCatalogue.sdkVersion). Read/Speak still use system voices; local-voice reading unlocks with Pro.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // Voices of one region, catalogue order kept.
    private func voices(in region: LocalTTSVoice.Region) -> [LocalTTSVoice] {
        VieNeuVoiceCatalogue.voices.filter { $0.region == region }
    }

    // Region heading shown in the picker.
    private func regionLabel(_ region: LocalTTSVoice.Region) -> String {
        switch region {
        case .north: "North"
        case .central: "Central"
        case .south: "South"
        }
    }

    // Plays the bundled preview clip for the chosen voice.
    private func play() {
        guard let data = VieNeuPreviewSamples.audioData(forVoice: selectedVoiceName),
              let newPlayer = try? AVAudioPlayer(data: data)
        else { return }
        player = newPlayer
        newPlayer.play()
        isPlaying = true
        // Clear the playing state when the clip ends.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(newPlayer.duration + 0.2))
            if player === newPlayer { isPlaying = false }
        }
    }

    // Stops the preview clip immediately.
    private func stop() {
        player?.stop()
        player = nil
        isPlaying = false
    }
}
