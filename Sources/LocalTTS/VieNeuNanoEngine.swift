import Foundation
import VieNeuNative

// Purpose: background VieNeu Nano synthesis, matching the Windows pipeline.
actor VieNeuNanoEngine {
    // Purpose: native pointer handed to the big-stack synthesis thread;
    // actor serialises load/unload around it.
    private struct NativeBox: @unchecked Sendable { let pointer: OpaquePointer }
    // Purpose: shared loaded engine reused across utterances.
    static let shared = VieNeuNanoEngine()

    // Purpose: Nano config fields used by the pipeline.
    private struct Config: Decodable {
        let vocab: [String: Int]
        let bos_id: Int64
        let eos_id: Int64
        let pad_id: Int64
        let flow_fps: Double?
        let emotion_tags: [String: String]?
    }

    // Purpose: one preset voice embedding from voices_v3_nano.json.
    private struct Preset: Decodable {
        let speaker_emb: [Float]
        let style: [[Float]]
    }
    // Purpose: preset file root keyed by display name.
    private struct Presets: Decodable { let presets: [String: Preset] }

    private var native: OpaquePointer?
    // Purpose: coalesce concurrent first loads (actor reentrancy guard).
    private var loadTask: Task<Void, Error>?
    // Purpose: unload must not destroy native mid-synthesis.
    private var synthesisInFlight = 0
    // Purpose: native synthesis stays serial, as it was on the actor.
    private var synthesisBusy = false
    private var synthesisWaiters: [CheckedContinuation<Void, Never>] = []
    private var config: Config?
    private var presets: [String: Preset] = [:]
    private var nullSpeaker: [Float] = []
    private var nullStyle: [Float] = []

    // Purpose: unload native sessions before model removal.
    func unload() async {
        // Purpose: wait out any running synthesis before destroying.
        while synthesisInFlight > 0 || loadTask != nil { try? await Task.sleep(for: .milliseconds(50)) }
        if let native { tp_vieneu_destroy(native) }
        native = nil
        config = nil
        presets = [:]
    }

    // Purpose: synthesize one text chunk into WAV data for the player.
    func synthesizeWAV(text: String, voice: LocalTTSVoice) async throws -> Data {
        let samples = try await synthesizeSamples(text: text, voice: voice)
        return Self.wavData(samples: samples)
    }

    // Purpose: synthesize sentence chunks with 250 ms gaps, like Windows.
    func synthesizeSamples(text: String, voice: LocalTTSVoice) async throws -> [Float] {
        try await ensureLoaded()
        guard let native, let config, let preset = presets[voice.name] else {
            throw TTSError.networkError("VieNeu voice \(voice.name) is missing from the model")
        }
        synthesisInFlight += 1
        await waitForSynthesisTurn()
        let nullSpeaker = self.nullSpeaker
        let nullStyle = self.nullStyle
        // Purpose: ORT/Rust native calls can overflow the small cooperative
        // thread stack and kill the app; run them on a big-stack thread.
        let box = NativeBox(pointer: native)
        // Purpose: completion hook back onto the actor.
        let finish: @Sendable () -> Void = { Task { await self.finishSynthesis() } }
        return try await withCheckedThrowingContinuation { continuation in
            let thread = Thread {
                do {
                    var samples: [Float] = []
                    for chunk in Self.chunks(text) {
                        if !samples.isEmpty { samples.append(contentsOf: [Float](repeating: 0, count: 6_000)) }
                        let phones = try Self.phonemize(native: box.pointer, chunk)
                        let ids = Self.encode(phones: phones, config: config)
                        samples.append(contentsOf: try Self.infer(
                            native: box.pointer, ids: ids, preset: preset, config: config,
                            nullSpeaker: nullSpeaker, nullStyle: nullStyle))
                    }
                    finish()
                    continuation.resume(returning: samples)
                } catch {
                    finish()
                    continuation.resume(throwing: error)
                }
            }
            thread.stackSize = 16 * 1024 * 1024
            thread.qualityOfService = .userInitiated
            thread.start()
        }
    }

    // Purpose: queue synthesis so one native engine runs at a time.
    private func waitForSynthesisTurn() async {
        if !synthesisBusy {
            synthesisBusy = true
            return
        }
        await withCheckedContinuation { synthesisWaiters.append($0) }
    }

    // Purpose: mark one synthesis finished and hand over the turn.
    private func finishSynthesis() {
        synthesisInFlight = max(0, synthesisInFlight - 1)
        if synthesisWaiters.isEmpty {
            synthesisBusy = false
        } else {
            synthesisWaiters.removeFirst().resume()
        }
    }

    // Purpose: load config, presets, constants and native sessions once.
    private func ensureLoaded() async throws {
        if native != nil { return }
        // Purpose: second caller waits for the in-flight load, never
        // creates a second native engine over the first.
        if let loadTask { try await loadTask.value; return }
        let task = Task { try await self.loadOnce() }
        loadTask = task
        defer { loadTask = nil }
        try await task.value
    }

    // Purpose: one actual engine load, run once per download.
    private func loadOnce() async throws {
        if native != nil { return }
        guard VieNeuModelManager.isDownloaded else {
            throw TTSError.networkError("VieNeu model not downloaded yet (Settings → Download model)")
        }
        guard await VieNeuModelManager.verifyHashes() else {
            throw TTSError.networkError("VieNeu model files failed hash verification; remove and download again")
        }
        let dir = VieNeuModelManager.modelDirectory
        let loadedConfig = try JSONDecoder().decode(
            Config.self, from: Data(contentsOf: dir.appendingPathComponent("config.json")))
        // Purpose: Nano encode is scalar-based; a future multi-scalar vocab
        // must fail loudly instead of silently dropping phonemes.
        let unsupported = loadedConfig.vocab.keys.filter {
            !$0.hasPrefix("<") && $0.unicodeScalars.count != 1
        }
        guard unsupported.isEmpty else {
            throw TTSError.networkError(
                "VieNeu model tokenizer changed; update TransPeek before using this model")
        }
        config = loadedConfig
        presets = try JSONDecoder().decode(
            Presets.self, from: Data(contentsOf: dir.appendingPathComponent("voices_v3_nano.json"))).presets
        nullSpeaker = try Self.readConstants(entry: "null_spk.npy", dir: dir)
        nullStyle = try Self.readConstants(entry: "null_style.npy", dir: dir)

        let frameworks = Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks")
        let ortPath = frameworks.appendingPathComponent("libonnxruntime.dylib").path
        let seaPath = frameworks.appendingPathComponent("libsea_g2p_rs.dylib").path
        let modelPath = dir.path
        // Purpose: session creation also runs native code; same big-stack
        // thread as synthesis so it cannot overflow the cooperative stack.
        let createdBox: NativeBox? = await withCheckedContinuation { continuation in
            let thread = Thread {
                var error = [CChar](repeating: 0, count: 512)
                let made = tp_vieneu_create(ortPath, seaPath, modelPath, &error, Int32(error.count))
                if made == nil {
                    // Purpose: carry the native message back via a side file
                    // is overkill; log it for Diagnose instead.
                    NSLog("VieNeu engine failed to load: %@", String(cString: error))
                }
                continuation.resume(returning: made.map(NativeBox.init))
            }
            thread.stackSize = 16 * 1024 * 1024
            thread.qualityOfService = .userInitiated
            thread.start()
        }
        guard let createdBox else {
            throw TTSError.networkError("VieNeu engine failed to load (see Console log)")
        }
        native = createdBox.pointer
    }

    // Purpose: read one constants.npz float array through the C bridge.
    private static func readConstants(entry: String, dir: URL) throws -> [Float] {
        var values: UnsafeMutablePointer<Float>?
        var count: Int32 = 0
        var error = [CChar](repeating: 0, count: 512)
        let ok = tp_vieneu_read_npz_floats(
            dir.appendingPathComponent("constants.npz").path, entry,
            &values, &count, &error, Int32(error.count))
        // Purpose: a non-positive count must never reach the buffer view.
        guard ok == 1, let values, count > 0 else {
            throw TTSError.networkError("VieNeu constants failed: \(String(cString: error))")
        }
        defer { tp_vieneu_free(values) }
        return Array(UnsafeBufferPointer(start: values, count: Int(count)))
    }

    // Purpose: phonemize with emotion cues split out, matching Windows.
    private static func phonemize(native: OpaquePointer, _ text: String) throws -> String {
        let cues = [
            "[cười]": "<|emotion_1|>", "[chuckle]": "<|emotion_1|>",
            "[thở dài]": "<|emotion_2|>", "[sigh]": "<|emotion_2|>",
            "[hắng giọng]": "<|emotion_3|>", "[clear throat]": "<|emotion_3|>",
        ]
        let pattern = #"(\[[^\]]+\]|<\|emotion_\d+\|>)"#
        let regex = try NSRegularExpression(pattern: pattern)
        let nsText = text as NSString
        var parts: [String] = []
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            if match.range.location > last {
                parts.append(nsText.substring(with: NSRange(location: last, length: match.range.location - last)))
            }
            parts.append(nsText.substring(with: match.range))
            last = match.range.location + match.range.length
        }
        if last < nsText.length { parts.append(nsText.substring(from: last)) }

        var output = ""
        for part in parts where !part.trimmingCharacters(in: .whitespaces).isEmpty {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            let piece: String
            if let cue = cues[trimmed.lowercased()] {
                piece = cue
            } else if trimmed.hasPrefix("<|emotion_") {
                piece = trimmed
            } else {
                piece = try nativePhonemize(native: native, part)
            }
            if piece.isEmpty { continue }
            if !output.isEmpty, let first = piece.first, !".,!?;:…".contains(first) { output += " " }
            output += piece
        }
        if !output.isEmpty, let last = output.last, !".,!?;:…".contains(last) { output += "." }
        return output
    }

    // Purpose: one sea-g2p C ABI call through the bridge.
    private static func nativePhonemize(native: OpaquePointer, _ text: String) throws -> String {
        var error = [CChar](repeating: 0, count: 512)
        guard let result = tp_vieneu_phonemize(native, text, &error, Int32(error.count)) else {
            throw TTSError.networkError("VieNeu phonemize failed: \(String(cString: error))")
        }
        defer { tp_vieneu_free(result) }
        return String(cString: result)
    }

    // Purpose: phoneme string to vocab ids with BOS/EOS, OOV dropped.
    private static func encode(phones: String, config: Config) -> [Int64] {
        var text = phones
        for (tag, replacement) in config.emotion_tags ?? [:] {
            text = text.replacingOccurrences(of: tag, with: replacement)
        }
        var ids: [Int64] = [config.bos_id]
        // Purpose: vocab stores combining marks separately (t̪ = t + U+032A);
        // iterate scalars so final consonants are not dropped as one grapheme.
        for scalar in text.unicodeScalars {
            if let id = config.vocab[String(scalar)] { ids.append(Int64(id)) }
        }
        ids.append(config.eos_id)
        return ids
    }

    // Purpose: run the four Nano graphs for one encoded chunk.
    private static func infer(native: OpaquePointer, ids: [Int64], preset: Preset, config: Config,
                              nullSpeaker: [Float], nullStyle: [Float]) throws -> [Float] {
        let style = preset.style.flatMap { $0 }
        var samples: UnsafeMutablePointer<Float>?
        var count: Int32 = 0
        var error = [CChar](repeating: 0, count: 512)
        let ok = ids.withUnsafeBufferPointer { idsBuffer in
            preset.speaker_emb.withUnsafeBufferPointer { speaker in
                style.withUnsafeBufferPointer { styleBuffer in
                    nullSpeaker.withUnsafeBufferPointer { nullSpeakerBuffer in
                        nullStyle.withUnsafeBufferPointer { nullStyleBuffer in
                            tp_vieneu_infer(
                                native, idsBuffer.baseAddress, Int32(ids.count),
                                config.bos_id, config.eos_id, config.pad_id,
                                speaker.baseAddress, Int32(preset.speaker_emb.count),
                                styleBuffer.baseAddress, Int32(style.count),
                                nullSpeakerBuffer.baseAddress, Int32(nullSpeaker.count),
                                nullStyleBuffer.baseAddress, Int32(nullStyle.count),
                                config.flow_fps ?? (24_000.0 / 256.0 / 6.0),
                                &samples, &count, &error, Int32(error.count))
                        }
                    }
                }
            }
        }
        guard ok == 1, let samples else {
            throw TTSError.networkError("VieNeu synthesis failed: \(String(cString: error))")
        }
        defer { tp_vieneu_free(samples) }
        return Array(UnsafeBufferPointer(start: samples, count: Int(count)))
    }

    // Purpose: split into <=140-character sentence chunks (Nano limit).
    static func chunks(_ text: String) -> [String] {
        var result: [String] = []
        var pieces: [String] = []
        let nsText = text.trimmingCharacters(in: .whitespacesAndNewlines) as NSString
        nsText.enumerateSubstrings(in: NSRange(location: 0, length: nsText.length),
                                   options: [.bySentences, .substringNotRequired]) { _, range, _, _ in
            pieces.append(nsText.substring(with: range).trimmingCharacters(in: .whitespaces))
        }
        if pieces.isEmpty && !text.isEmpty { pieces = [text] }
        for piece in pieces where !piece.isEmpty {
            var rest = piece
            while rest.count > 140 {
                let limit = rest.index(rest.startIndex, offsetBy: 140)
                let cut = rest[..<limit].lastIndex(of: " ") ?? limit
                result.append(String(rest[..<cut]).trimmingCharacters(in: .whitespaces))
                rest = String(rest[cut...]).trimmingCharacters(in: .whitespaces)
            }
            if !rest.isEmpty { result.append(rest) }
        }
        return result
    }

    // Purpose: float samples to 16-bit PCM WAV at 24 kHz.
    static func wavData(samples: [Float]) -> Data {
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(Data("RIFF".utf8))
        append(UInt32(36 + samples.count * 2))
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(24_000)); append(UInt32(48_000)); append(UInt16(2)); append(UInt16(16))
        data.append(Data("data".utf8))
        append(UInt32(samples.count * 2))
        for sample in samples {
            append(Int16(max(-1, min(1, sample)) * Float(Int16.max)))
        }
        return data
    }
}
