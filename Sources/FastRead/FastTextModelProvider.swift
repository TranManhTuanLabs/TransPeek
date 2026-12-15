import Foundation

/// fastText model provider (Manh 2026-12-15): weights are
/// CC BY-SA 3.0, so never bundled — downloaded on demand like OCR
/// data into Application Support/TransPeek/lid.176.ftz. No model
/// (offline, not downloaded, bad file) = old evidence path.
enum FastTextModelProvider {
    // Official fastText supervised model download.
    private static let modelURL = URL(
        string: "https://dl.fbaipublicfiles.com/fasttext/supervised-models/lid.176.ftz"
    )!

    private static let lock = NSLock()
    private static var cachedModel: FastTextLanguageModel?
    private static var loadAttempted = false
    private static var downloadStarted = false

    // Model file path next to the reading log.
    static var modelFileURL: URL {
        FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        )[0]
        .appendingPathComponent("TransPeek", isDirectory: true)
        .appendingPathComponent("lid.176.ftz")
    }

    // Loaded model or nil (fallback); starts the one-time
    // background download when the file is missing.
    static func model() -> FastTextLanguageModel? {
        lock.lock()
        defer { lock.unlock() }
        if cachedModel != nil || loadAttempted { return cachedModel }
        if FileManager.default.fileExists(atPath: modelFileURL.path) {
            loadAttempted = true
            cachedModel = FastTextLanguageModel.load(from: modelFileURL)
            return cachedModel
        }
        if !downloadStarted {
            downloadStarted = true
            Task { _ = await download() }
        }
        return nil
    }

    // Settings row status: model file present on disk.
    static var isDownloaded: Bool {
        FileManager.default.fileExists(atPath: modelFileURL.path)
    }

    // Settings Download button: fetch now, then load for use.
    static func downloadNow() async -> Bool {
        let ok = await download()
        if ok {
            lock.lock()
            cachedModel = nil
            loadAttempted = false
            lock.unlock()
            _ = model()
        }
        return ok && isDownloaded
    }

    // Settings Remove button: delete file, back to fallback.
    static func remove() {
        lock.lock()
        cachedModel = nil
        loadAttempted = true
        downloadStarted = true
        lock.unlock()
        try? FileManager.default.removeItem(at: modelFileURL)
    }

    // Download to a temp file, then replace; false when offline.
    private static func download() async -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: modelFileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let (data, response) = try await URLSession.shared.data(
                from: modelURL
            )
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  data.count > 100_000 else { return false }
            let temp = modelFileURL.appendingPathExtension("download")
            try data.write(to: temp)
            _ = try FileManager.default.replaceItemAt(
                modelFileURL, withItemAt: temp
            )
            return true
        } catch {
            // Offline or blocked: old path, next launch retries.
            return false
        }
    }
}
