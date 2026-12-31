import CryptoKit
import Foundation

// Purpose: pinned VieNeu Nano data download; engines stay bundled in the app.
@MainActor
final class VieNeuModelManager: NSObject, ObservableObject {
    // Purpose: shared model state for Settings and the provider.
    static let shared = VieNeuModelManager()

    // Purpose: current download/readiness state.
    @Published private(set) var status: VieNeuEngineStatus = .notInstalled

    // Purpose: one pinned data file in the model manifest.
    struct ModelFile: Sendable {
        let name: String
        let url: URL
        let size: Int64
        // Purpose: SHA-256, or Git blob SHA-1 for small non-LFS files.
        let hash: String
    }

    // Purpose: pinned revisions and hashes; updates ride app releases.
    static let files: [ModelFile] = {
        let hf = "https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Nano/resolve/58743fbdfbc6675cfdbe7b6f6d75489660cb16d9"
        return [
            ModelFile(name: "text_encoder.onnx", url: URL(string: "\(hf)/text_encoder.onnx?download=true")!,
                      size: 26_519_943, hash: "204f02cccae1f16ccb2d3840f05721a37fe250b82cbd456337a0ccb49615e4bf"),
            ModelFile(name: "duration_predictor.onnx", url: URL(string: "\(hf)/duration_predictor.onnx?download=true")!,
                      size: 727_809, hash: "20fd7fa60006d0a48ee82e0451b3f920d2052588c083c756cce669f3947c0a68"),
            ModelFile(name: "vector_estimator.onnx", url: URL(string: "\(hf)/vector_estimator.onnx?download=true")!,
                      size: 155_132_418, hash: "c6c1d4398ca35d3ad1bd3f0459413d1b975d09e7f2f3a2b4493a7b92bbf6ce93"),
            ModelFile(name: "codec_decoder.onnx", url: URL(string: "\(hf)/codec_decoder.onnx?download=true")!,
                      size: 99_319_941, hash: "b0ab15e7828a39d53679e25b1ba4ba415a61311307202a6323130b9e1cc3029d"),
            ModelFile(name: "config.json", url: URL(string: "\(hf)/config.json?download=true")!,
                      size: 2_927, hash: "28775f73b90821ca586215eedc7c20be83d02ee3"),
            ModelFile(name: "constants.npz", url: URL(string: "\(hf)/constants.npz?download=true")!,
                      size: 53_448, hash: "7c011938effe41687a9af85107a31a040dfcf0fb3d0f048ec10f4fb65c1a8829"),
            ModelFile(name: "voices_v3_nano.json",
                      url: URL(string: "https://raw.githubusercontent.com/pnnbao97/VieNeu-TTS/a7dc51b5fb306b415216a9064e71dbaff2d2bc3e/src/vieneu/assets/voices_v3_nano.json")!,
                      size: 2_316_799, hash: "34b7394c10dc9783da7e28a1d387468a52b24129"),
            ModelFile(name: "sea_g2p.bin",
                      url: URL(string: "https://github.com/pnnbao97/sea-g2p/releases/download/v0.13.0/sea_g2p.bin")!,
                      size: 62_829_820, hash: "4346e690d0711ebc5231e7a42c5c88aaf6e40377e894b4617c018fd81c6f4096"),
        ]
    }()

    // Purpose: model folder in Application Support (sandbox container later);
    // nonisolated so the background engine and file checks can read it.
    nonisolated static var modelDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("TransPeek/models/vieneu-nano", isDirectory: true)
    }

    // Purpose: in-flight download task, cancelled only by Remove.
    private var downloadTask: Task<Void, Never>?
    // Purpose: delegate continuation for the file currently downloading.
    private var fileContinuation: CheckedContinuation<URL, Error>?
    // Purpose: byte progress for the current file.
    private var currentWritten: Int64 = 0
    private var completedBytes: Int64 = 0
    private var totalBytes: Int64 = 1

    // Purpose: refresh status from exact pinned file sizes.
    func refreshStatus() {
        if case .downloading = status { return }
        status = Self.isDownloaded ? .ready : .notInstalled
    }

    // Purpose: true only when every pinned file exists at exact size.
    nonisolated static var isDownloaded: Bool {
        files.allSatisfy { file in
            let path = modelDirectory.appendingPathComponent(file.name).path
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value
            return size == file.size
        }
    }

    // Purpose: explicit Settings download; Speak never starts this.
    func download() {
        guard downloadTask == nil else { return }
        status = .downloading(percent: 0)
        downloadTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.downloadMissing()
                self.status = .ready
            } catch {
                self.status = .error(error.localizedDescription)
            }
            self.downloadTask = nil
        }
    }

    // Purpose: remove model data and unload the engine.
    func remove() {
        downloadTask?.cancel()
        downloadTask = nil
        Task {
            await VieNeuNanoEngine.shared.unload()
            try? FileManager.default.removeItem(at: Self.modelDirectory)
            await MainActor.run { self.status = .notInstalled }
        }
    }

    // Purpose: verify every file hash off the main actor before engine load.
    nonisolated static func verifyHashes() async -> Bool {
        await Task.detached(priority: .utility) {
            files.allSatisfy { verify(file: $0, at: modelDirectory.appendingPathComponent($0.name)) }
        }.value
    }

    // Purpose: download missing files sequentially with real percent.
    private func downloadMissing() async throws {
        try FileManager.default.createDirectory(at: Self.modelDirectory, withIntermediateDirectories: true)
        let missing = Self.files.filter { file in
            let path = Self.modelDirectory.appendingPathComponent(file.name).path
            let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value
            return size != file.size
        }
        totalBytes = max(1, missing.reduce(0) { $0 + $1.size })
        completedBytes = 0
        for file in missing {
            try Task.checkCancellation()
            let destination = Self.modelDirectory.appendingPathComponent(file.name)
            let part = destination.appendingPathExtension("part")
            try? FileManager.default.removeItem(at: part)
            try? FileManager.default.removeItem(at: destination)
            var lastError: Error?
            for attempt in 1...3 {
                do {
                    currentWritten = 0
                    let downloaded = try await downloadFile(file.url)
                    try FileManager.default.moveItem(at: downloaded, to: part)
                    let size = (try FileManager.default.attributesOfItem(atPath: part.path)[.size] as? NSNumber)?.int64Value
                    guard size == file.size else {
                        throw NSError(domain: "VieNeuModel", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: "\(file.name): got \(size ?? 0) of \(file.size) bytes"])
                    }
                    let verified = await Task.detached(priority: .utility) {
                        Self.verify(file: file, at: part)
                    }.value
                    guard verified else {
                        throw NSError(domain: "VieNeuModel", code: 2,
                                      userInfo: [NSLocalizedDescriptionKey: "\(file.name): hash mismatch"])
                    }
                    try FileManager.default.moveItem(at: part, to: destination)
                    lastError = nil
                    break
                } catch {
                    lastError = error
                    try? FileManager.default.removeItem(at: part)
                    if attempt < 3 { try await Task.sleep(for: .seconds(attempt * 2)) }
                }
            }
            if let lastError { throw lastError }
            completedBytes += file.size
            status = .downloading(percent: min(99, Int(completedBytes * 100 / totalBytes)))
        }
    }

    // Purpose: one URLSession download with byte progress callbacks.
    private func downloadFile(_ url: URL) async throws -> URL {
        var request = URLRequest(url: url)
        request.setValue("TransPeek/0.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 1800
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return try await withCheckedThrowingContinuation { continuation in
            fileContinuation = continuation
            session.downloadTask(with: request).resume()
        }
    }

    // Purpose: stream-hash one file without loading it into memory.
    nonisolated private static func verify(file: ModelFile, at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        if file.hash.count == 64 {
            var hasher = SHA256()
            while let data = try? handle.read(upToCount: 1_048_576), !data.isEmpty {
                hasher.update(data: data)
            }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined() == file.hash
        }
        var hasher = Insecure.SHA1()
        hasher.update(data: Data("blob \(file.size)\0".utf8))
        while let data = try? handle.read(upToCount: 1_048_576), !data.isEmpty {
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined() == file.hash
    }
}

// Purpose: URLSession progress and completion for model downloads.
extension VieNeuModelManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                                totalBytesExpectedToWrite: Int64) {
        Task { @MainActor in
            self.currentWritten = totalBytesWritten
            let percent = Int((self.completedBytes + totalBytesWritten) * 100 / self.totalBytes)
            self.status = .downloading(percent: min(99, max(0, percent)))
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                                didFinishDownloadingTo location: URL) {
        // Purpose: move out of the temporary location before returning.
        let kept = FileManager.default.temporaryDirectory
            .appendingPathComponent("vieneu-\(UUID().uuidString).part")
        do {
            try FileManager.default.moveItem(at: location, to: kept)
            Task { @MainActor in
                self.fileContinuation?.resume(returning: kept)
                self.fileContinuation = nil
            }
        } catch {
            Task { @MainActor in
                self.fileContinuation?.resume(throwing: error)
                self.fileContinuation = nil
            }
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
                                didCompleteWithError error: Error?) {
        guard let error else { return }
        Task { @MainActor in
            self.fileContinuation?.resume(throwing: error)
            self.fileContinuation = nil
        }
    }
}
