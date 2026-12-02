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
/// CPU & memory goes to `cpu.log`, read finishes go to `read.log`.
@MainActor
enum DiagnosticsLog {
    /// CPU & memory log file: `~/Library/Application Support/TransPeek/cpu.log`.
    static let cpuLogFileName = "cpu.log"
    /// Read-finish log file: `~/Library/Application Support/TransPeek/read.log`.
    static let readLogFileName = "read.log"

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

    /// Timestamp for a log line (`2026-12-03 02:30:00`).
    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date())
    }
}
