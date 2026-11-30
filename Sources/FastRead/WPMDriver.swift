import Foundation

/// WPM timer driver (SwiftRead direction, step 2b-2 — Manh 2026-11-29):
/// the timer is the clock. It steps the cursor one unit at a time
/// at the reading pace — a slide (Style 1) or a line (Style 2) — and
/// reports the first token of each new unit, so the player (and the
/// reader) move unit by unit. The delays match the ViewModel's two
/// timer tasks exactly: a slide stays for the engine's `delayMs`,
/// a line stays for its words / WPM (the same formula as
/// `startStyle2PlaybackTask`). The player owns the cursor; this
/// driver only steps it. Nothing in the app uses it yet — the
/// ViewModel wiring comes in a later step.
@MainActor
final class WPMDriver: WordPlayerDriver {
    /// The unit this driver steps: a slide (Style 1) or a line
    /// (Style 2).
    enum Unit {
        case slide
        case line
    }

    var isPlaying: Bool = false
    var onAdvance: (@MainActor (Int) -> Void)?
    var onFinished: (@MainActor () -> Void)?

    private let engine: RSVPEngine
    private let map: TokenIndexMap
    private let unit: Unit
    private var task: Task<Void, Never>?
    private var currentUnitIndex: Int = 0

    init(engine: RSVPEngine, map: TokenIndexMap, unit: Unit) {
        self.engine = engine
        self.map = map
        self.unit = unit
    }

    /// Start stepping from the unit containing `tokenIndex`. No-op
    /// (and not playing) when already at the last unit — there is
    /// nothing to advance to.
    func play(from tokenIndex: Int) {
        guard !map.tokens.isEmpty else { return }
        currentUnitIndex = unitIndex(forTokenIndex: tokenIndex)
        guard currentUnitIndex < unitCount - 1 else {
            isPlaying = false
            return
        }
        isPlaying = true
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let (delayMs, isLast) = self.delayAndLast(for: self.currentUnitIndex)
                if isLast {
                    self.isPlaying = false
                    self.onFinished?()
                    break
                }
                try? await Task.sleep(nanoseconds: UInt64(delayMs * 1_000_000))
                guard !Task.isCancelled else { break }
                self.currentUnitIndex += 1
                self.onAdvance?(self.startToken(for: self.currentUnitIndex))
            }
        }
    }

    /// Pause, keeping the unit position. Resume restarts the timer
    /// from the kept unit (the player calls `play` again with the
    /// same driver and no `from`).
    func pause() {
        task?.cancel()
        task = nil
        isPlaying = false
    }

    /// Stop advancing.
    func stop() {
        task?.cancel()
        task = nil
        isPlaying = false
    }

    // MARK: - Units

    /// Number of units (slides or lines) in this read.
    private var unitCount: Int {
        switch unit {
        case .slide: engine.slides.count
        case .line: map.lineStartWordIndices.count
        }
    }

    /// Unit containing `tokenIndex`, clamped to the last unit.
    private func unitIndex(forTokenIndex tokenIndex: Int) -> Int {
        let index: Int?
        switch unit {
        case .slide: index = map.slideIndex(forTokenIndex: tokenIndex)
        case .line: index = map.lineIndex(forTokenIndex: tokenIndex)
        }
        return min(max(index ?? 0, 0), max(unitCount - 1, 0))
    }

    /// First token of the unit at `unitIndex`.
    private func startToken(for unitIndex: Int) -> Int {
        switch unit {
        case .slide: map.slideStartWordIndices[unitIndex]
        case .line: map.lineStartWordIndices[unitIndex]
        }
    }

    /// Words in the line at `lineIndex` (Style 2 delay input).
    private func wordCount(forLine lineIndex: Int) -> Int {
        let starts = map.lineStartWordIndices
        let start = starts[lineIndex]
        let end = lineIndex + 1 < starts.count ? starts[lineIndex + 1] : map.tokens.count
        return end - start
    }

    /// Delay + "is this the last unit" for `unitIndex`, matching
    /// the ViewModel's timer tasks: a slide uses the engine's
    /// `delayMs`; a line uses words / WPM.
    private func delayAndLast(for unitIndex: Int) -> (delayMs: Double, isLast: Bool) {
        let isLast = unitIndex >= unitCount - 1
        switch unit {
        case .slide:
            return (engine.slides[unitIndex].delayMs, isLast)
        case .line:
            let words = wordCount(forLine: unitIndex)
            let delay = Double(words) / Double(max(map.wpm, 1)) * 60_000
            return (delay, isLast)
        }
    }
}
