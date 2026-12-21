import AVFoundation
import SwiftUI

// Settings preview for local voices (Manh 2026-12-21): hear each
// VieNeu preset read one fixed mixed Vietnamese–English sample and
// pick the default by ear. Preview audio was generated offline with
// the pinned VieNeu SDK and is labelled preview; Speak/Read use the
// local VieNeu server when VieNeu Local is selected in Service.
// Listening is allowed while locked so the voices can be judged;
// using a local voice in Read/Speak stays Pro. The status row shows
// honest server state with Retry, shared with Windows. Spec:
// docs/FEATURES/SPEECH_ENGINE.md §3.
struct LocalVoicePreviewSettingsView: View {
    // Voice currently chosen in the picker; starts at the temporary
    // default Minh Quân.
    @State private var selectedVoiceName = VieNeuTTSProvider.selectedVoiceName
    // Player for the preview clip; replaced on every Play.
    @State private var player: AVAudioPlayer?
    // Whether a preview clip is playing right now.
    @State private var isPlaying = false
    // VieNeu engine/server status; checked on appear and on Retry.
    @State private var engineStatus: VieNeuEngineStatus = .checking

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

        // Engine status row: Not installed / Checking / Ready (Done)
        // / Error, with Retry re-checking the local server. No
        // download percentage: Mac downloads no model yet.
        HStack {
            if engineStatus == .checking {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: engineStatus.iconSystemName)
            }
            Text(engineStatus.label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Retry") {
                Task { await refreshEngineStatus() }
            }
            .disabled(engineStatus == .checking)
        }
        .task { await refreshEngineStatus() }

        // Honest status: preview clips bundled, Speak via server.
        Text("Local voice (Pro) — VieNeu v3 Turbo, SDK \(VieNeuVoiceCatalogue.sdkVersion). Samples are preview clips; Read/Speak use the local VieNeu server when VieNeu Local is selected in Service above.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    // Re-checks the local VieNeu server health/models endpoint.
    private func refreshEngineStatus() async {
        engineStatus = .checking
        engineStatus = await VieNeuEngineStatus.check(baseURL: VieNeuTTSProvider.serverBaseURL)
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
