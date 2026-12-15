import AppKit
import Defaults
import Foundation

/// Diagnostics logs (Manh 2026-12-03): lightweight `.txt` logs the
/// user can turn on from the menubar menu (Diagnose submenu) while
/// investigating a problem, then turn off again. Default OFF — when
/// off, nothing is written and nothing runs, so it costs nothing.
///
/// One file per incident type (like the Windows tray Diagnose menu,
/// where each incident has its own log file and its own menu items):
/// CPU & memory goes to `cpu.log`, read finishes go to `read.log`,
/// on-page highlight + voice auto-switch share `reading.log` so
/// their events stay on one timeline for diagnosis.
@MainActor
enum DiagnosticsLog {
    /// CPU & memory log file: `~/Library/Application Support/TransPeek/cpu.log`.
    static let cpuLogFileName = "cpu.log"
    /// Read-finish log file: `~/Library/Application Support/TransPeek/read.log`.
    static let readLogFileName = "read.log"
    /// Reading log file: highlight + auto-switch on one timeline.
    static let readingLogFileName = "reading.log"

    /// Whether recording is on (persisted; default OFF).
    static var isEnabled: Bool {
        get { Defaults[.diagnosticsLoggingEnabled] }
        set {
            Defaults[.diagnosticsLoggingEnabled] = newValue
            if newValue { startSampler() } else { stopSampler() }
        }
    }

    /// Turn recording on at launch if the setting was left on.
    static func startIfEnabled() {
        guard isEnabled else { return }
        startSampler()
    }

    /// One line in `read.log` when a read finishes (time, elapsed,
    /// whether the congratulations should show). Only writes when
    /// recording is on. `congratulationsShown` is the view-model
    /// state at finish time (`isFinished` true and `elapsedSeconds`
    /// set, so the completion line is non-nil) — the line records
    /// that model state plus the thread, so a missing congratulations
    /// on screen can be told apart from a finish that never ran (or
    /// ran off the main thread).
    static func logReadFinished(elapsed: TimeInterval?, congratulationsShown: Bool) {
        guard isEnabled else { return }
        let seconds = elapsed.map { String(format: "%.1fs", $0) } ?? "?"
        let main = Thread.isMainThread ? "main" : "background"
        appendLine("read finished elapsed=\(seconds) congratulations=\(congratulationsShown ? "show" : "hide") thread=\(main)", to: readLogURL)
    }


    /// Current reading session id shared by highlight/auto-switch.
    private static var currentReadingSessionID: Int?
    /// Session id waiting for its auto-switch line.
    private static var pendingAutoSwitchSessionID: Int?
    /// Next reading session id.
    private static var nextReadingSessionID = 1

    /// Begin one reading session for log correlation.
    @discardableResult
    static func beginReadingSession() -> Int {
        let id = nextReadingSessionID
        nextReadingSessionID += 1
        currentReadingSessionID = id
        pendingAutoSwitchSessionID = id
        return id
    }

    /// Claim the session id for one auto-switch line.
    private static func claimAutoSwitchSessionID() -> Int {
        if let pendingAutoSwitchSessionID {
            self.pendingAutoSwitchSessionID = nil
            return pendingAutoSwitchSessionID
        }
        let id = beginReadingSession()
        pendingAutoSwitchSessionID = nil
        return id
    }

    /// Log one auto-switch decision (Manh 2026-12-12).
    static func logAutoSwitch(
        source: String,
        fallbackLanguage: String,
        candidates: Set<String>,
        coreCandidates: Set<String>,
        segments: [(language: String, firstTokenIndex: Int, lastTokenIndex: Int, rate: Double, text: String)],
        margin: Double = 0,
        wordEvidence: [String] = [],
        fastTextUsed: Bool = false
    ) {
        guard isEnabled else { return }
        let sessionID = claimAutoSwitchSessionID()
        let candidateList = candidates.sorted().joined(separator: ",")
        let coreList = coreCandidates.sorted().joined(separator: ",")
        let extraList = candidates.subtracting(coreCandidates).sorted().joined(separator: ",")
        let segmentList = segments.map { segment in
            "\(segment.language)[\(segment.firstTokenIndex)-\(segment.lastTokenIndex)]@\(String(format: "%.2f", segment.rate))x:\"\(preview(segment.text))\""
        }.joined(separator: " | ")
        var lines = [
            "[AutoSwitch] session=\(sessionID) source=\(source) fallback=\(fallbackLanguage) candidates=\(candidateList) core=\(coreList) extra=\(extraList.isEmpty ? "none" : extraList) margin=\(String(format: "%.2f", margin)) fastText=\(fastTextUsed ? "on" : "off") segments: \(segmentList)"
        ]
        // Per-word evidence shows why the path chose each voice.
        if !wordEvidence.isEmpty {
            lines.append("[AutoSwitch] evidence: \(wordEvidence.joined(separator: " "))")
        }
        appendBlock(lines.joined(separator: "\n"), to: readingLogURL)
    }

    /// Log highlight structure at session start (Manh 2026-12-12).
    static func logHighlightSession(
        source: String,
        blockText: String,
        blockFrame: CGRect,
        sentences: [(range: NSRange, text: String)],
        clusters: [(range: NSRange, text: String)],
        layers: String
    ) {
        guard isEnabled else { return }
        var lines = [
            "[Highlight] session=\(currentReadingSessionID ?? 0) source=\(source) layers=\(layers) blockFrame=\(frameText(blockFrame)) block=\"\(preview(blockText))\""
        ]
        for (index, sentence) in sentences.enumerated() {
            lines.append("[Highlight] sentence \(index) range=\(rangeText(sentence.range)) text=\"\(preview(sentence.text))\"")
        }
        for (index, cluster) in clusters.enumerated() {
            lines.append("[Highlight] cluster \(index) range=\(rangeText(cluster.range)) text=\"\(preview(cluster.text))\"")
        }
        if clusters.isEmpty {
            lines.append("[Highlight] cluster none (single paragraph/block)")
        }
        appendBlock(lines.joined(separator: "\n"), to: readingLogURL)
    }

    /// Log highlight transition and drawable frames (Manh 2026-12-12).
    static func logHighlightTransition(
        word: String,
        wordRange: NSRange,
        wordFrame: CGRect?,
        sentenceIndex: Int?,
        sentenceRange: NSRange?,
        sentenceText: String?,
        sentenceFrame: CGRect?,
        clusterIndex: Int?,
        clusterRange: NSRange?,
        clusterText: String?,
        clusterFrame: CGRect?,
        blockFrame: CGRect
    ) {
        guard isEnabled else { return }
        let sentence = sentenceIndex.map(String.init) ?? "none"
        let cluster = clusterIndex.map(String.init) ?? "none"
        appendLine(
            "[Highlight] transition session=\(currentReadingSessionID ?? 0) word=\"\(preview(word))\" wordRange=\(rangeText(wordRange)) wordFrame=\(frameText(wordFrame)) sentence=\(sentence) sentenceRange=\(rangeText(sentenceRange)) sentenceFrame=\(frameText(sentenceFrame)) sentenceText=\"\(preview(sentenceText ?? ""))\" cluster=\(cluster) clusterRange=\(rangeText(clusterRange)) clusterFrame=\(frameText(clusterFrame)) clusterText=\"\(preview(clusterText ?? ""))\" blockFrame=\(frameText(blockFrame))",
            to: readingLogURL
        )
    }

    /// Log one spoken-word highlight callback.
    static func logHighlightWord(
        word: String,
        wordRange: NSRange,
        wordFrame: CGRect?,
        sentenceIndex: Int?,
        clusterIndex: Int?
    ) {
        guard isEnabled else { return }
        appendLine(
            "[Highlight] word session=\(currentReadingSessionID ?? 0) text=\"\(preview(word))\" range=\(rangeText(wordRange)) frame=\(frameText(wordFrame)) sentence=\(sentenceIndex.map(String.init) ?? "none") cluster=\(clusterIndex.map(String.init) ?? "none")",
            to: readingLogURL
        )
    }

    /// Log one highlight visibility event.
    static func logHighlightEvent(_ event: String) {
        guard isEnabled else { return }
        appendLine(
            "[Highlight] event session=\(currentReadingSessionID ?? 0) \(event)",
            to: readingLogURL
        )
    }

    /// Open the CPU log file (creates it first if it does not exist
    /// yet, so Open works even before anything has been recorded).
    static func openCPULog() {
        openLogFile(cpuLogURL)
    }

    /// Open the read-finish log file (creates it first if it does not
    /// exist yet, so Open works even before anything has been recorded).
    static func openReadLog() {
        openLogFile(readLogURL)
    }

    /// Open the combined highlight + auto-switch log file.
    static func openReadingLog() {
        openLogFile(readingLogURL)
    }

    // MARK: - Private

    /// The 5-minute sampler task (nil when recording is off).
    private static var samplerTask: Task<Void, Never>?

    /// The CPU log file URL (`Application Support/TransPeek/cpu.log`).
    private static var cpuLogURL: URL {
        supportDirectory.appendingPathComponent(cpuLogFileName)
    }

    /// The read log file URL (`Application Support/TransPeek/read.log`).
    private static var readLogURL: URL {
        supportDirectory.appendingPathComponent(readLogFileName)
    }

    /// The combined reading log file URL.
    private static var readingLogURL: URL {
        supportDirectory.appendingPathComponent(readingLogFileName)
    }

    /// `Application Support/TransPeek/` (the app's support directory).
    private static var supportDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support.appendingPathComponent("TransPeek", isDirectory: true)
    }

    /// Start the 5-minute CPU sampler (no-op if already running).
    private static func startSampler() {
        guard samplerTask == nil else { return }
        samplerTask = Task {
            // First sample has no previous CPU time to compare with,
            // so it logs memory only; later samples log the CPU delta.
            var previous = sample()
            if let baseline = previous {
                appendLine("cpu=— mem=\(baseline.memoryMB)MB (recording started)", to: cpuLogURL)
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard !Task.isCancelled else { break }
                guard let current = sample() else { continue }
                if let baseline = previous {
                    let wall = current.wall.timeIntervalSince(baseline.wall)
                    let cpu = wall > 0
                        ? max(0, (current.cpuTime - baseline.cpuTime) / wall * 100)
                        : 0
                    appendLine("cpu=\(String(format: "%.1f", cpu))% mem=\(current.memoryMB)MB", to: cpuLogURL)
                }
                previous = current
            }
        }
    }

    /// Stop the 5-minute CPU sampler.
    private static func stopSampler() {
        samplerTask?.cancel()
        samplerTask = nil
    }

    /// One sample: total CPU time (user + system, seconds), resident
    /// memory (MB), and the wall-clock time of the sample.
    private struct Sample {
        let cpuTime: TimeInterval
        let memoryMB: Int
        let wall: Date
    }

    /// Read this process's CPU time + resident memory via Mach
    /// `task_info` (no subprocess, no `ps`). Returns nil on failure.
    private static func sample() -> Sample? {
        var info = task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<task_basic_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let cpu = TimeInterval(info.user_time.seconds) + TimeInterval(info.user_time.microseconds) / 1_000_000
            + TimeInterval(info.system_time.seconds) + TimeInterval(info.system_time.microseconds) / 1_000_000
        let memMB = Int(info.resident_size) / 1_000_000
        return Sample(cpuTime: cpu, memoryMB: memMB, wall: Date())
    }

    /// Open one log file (creates it first if it does not exist yet).
    private static func openLogFile(_ url: URL) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if !FileManager.default.fileExists(atPath: url.path) {
                try "[\(timestamp())] diagnostics log opened\n".write(to: url, atomically: true, encoding: .utf8)
            }
            NSWorkspace.shared.open(url)
        } catch {
            // Diagnostics must never crash the app.
        }
    }


    /// Append one session block with app version header.
    private static func appendBlock(_ block: String, to url: URL) {
        appendRaw("\nTransPeek \(appVersion) (\(buildNumber))\n\n[\(timestamp())] \(block)\n", to: url)
    }

    /// Running app version for log headers.
    private static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    /// Running build number for log headers.
    private static var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    /// One-line truncated text preview for logs.
    private static func preview(_ text: String) -> String {
        let oneLine = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\"", with: "'")
        return oneLine.count <= 180 ? oneLine : String(oneLine.prefix(180)) + "…"
    }

    /// Format an optional text range for logs.
    private static func rangeText(_ range: NSRange?) -> String {
        guard let range else { return "none" }
        return "\(range.location)+\(range.length)"
    }

    /// Format an optional frame for logs.
    private static func frameText(_ frame: CGRect?) -> String {
        guard let frame else { return "none" }
        return String(
            format: "(%.0f,%.0f %.0fx%.0f)",
            frame.origin.x, frame.origin.y, frame.width, frame.height
        )
    }

    /// Append raw text to one log file without crashing.
    private static func appendRaw(_ text: String, to url: URL) {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                if let data = text.data(using: .utf8) { try handle.write(contentsOf: data) }
            } else {
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            // Diagnostics must never crash the app.
        }
    }

    /// Append one timestamped line to one log file. Never throws and
    /// never crashes — diagnostics must not break the app.
    private static func appendLine(_ line: String, to url: URL) {
        let text = "[\(timestamp())] \(line)\n"
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                if let data = text.data(using: .utf8) { try handle.write(contentsOf: data) }
            } else {
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            // Diagnostics must never crash the app.
        }
    }

    /// Timestamp for a log line, with milliseconds for timeline work.
    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }
}
