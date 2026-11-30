import Foundation

/// WordPlayer (SwiftRead direction, step 2a — Manh 2026-11-29):
/// one shared reading engine interface for the reader. Two drivers
/// advance the same word cursor (`currentTokenIdx`): the TTS driver
/// (voice is the clock — it reports each spoken word) and the WPM
/// driver (timer is the clock — it steps the cursor at the reading
/// speed). The player owns the cursor, so switching drivers — e.g.
/// toggling the speaker mid-read — never loses the position: pause
/// keeps it, resume continues from it, stop resets it.
///
/// This step is the interface + the player only. No driver exists
/// yet and nothing in the app uses it — the real drivers (TTS +
/// WPM adapters) and the ViewModel wiring come in later steps.
/// The player is @MainActor (step 2b-1): the drivers run async
/// work (a timer task, a speech delegate) and the cursor is shared
/// with the @MainActor ViewModel, so the player and its drivers all
/// live on the main actor — Swift 6 forbids a plain driver from
/// capturing itself in a Task. Tests are @MainActor too.
@MainActor
protocol WordPlayerDriver: AnyObject {
    /// True while this driver is advancing the cursor.
    var isPlaying: Bool { get }
    /// Called by the driver when the word changes (token index).
    var onAdvance: (@MainActor (Int) -> Void)? { get set }
    /// Called by the driver when it stops on its own (the utterance
    /// ends, or the timer reaches the last unit). Not called for
    /// pause/stop — the player knows about those.
    var onFinished: (@MainActor () -> Void)? { get set }
    /// Start advancing from `tokenIndex`.
    func play(from tokenIndex: Int)
    /// Pause, keeping the driver's position.
    func pause()
    /// Stop advancing.
    func stop()
}

/// The shared word cursor + driver switcher. One player per read,
/// built from the read's `TokenIndexMap`.
@MainActor
final class WordPlayer {
    /// The token list this player reads.
    let map: TokenIndexMap
    /// Current word position (token index). The word cursor — every
    /// feature reads the position from here, not from a slide or a
    /// timer of its own.
    private(set) var currentTokenIdx: Int
    /// True while a driver is advancing the cursor.
    private(set) var isPlaying: Bool = false
    /// Fired whenever the cursor moves (word changed).
    var onTokenIndexChanged: (@MainActor (Int) -> Void)?
    /// Fired when the driver finishes on its own (the read ends).
    var onFinished: (@MainActor () -> Void)?

    private var driver: WordPlayerDriver?

    init(map: TokenIndexMap, startTokenIndex: Int = 0) {
        self.map = map
        self.currentTokenIdx = map.tokens.isEmpty
            ? 0
            : min(max(startTokenIndex, 0), map.tokens.count - 1)
    }

    /// Start (or resume) reading with `driver`. Switching drivers
    /// keeps the cursor: the old driver stops, the position stays
    /// (or moves to `from` first when given), and the new driver
    /// starts from the cursor. Resume after pause is just `play`
    /// with the same driver and no `from`.
    func play(with driver: WordPlayerDriver, from tokenIndex: Int? = nil) {
        guard !map.tokens.isEmpty else { return }
        // Detach the old driver first: a replaced driver must not
        // move the cursor anymore.
        self.driver?.onAdvance = nil
        self.driver?.onFinished = nil
        self.driver?.stop()
        self.driver = driver
        if let from = tokenIndex {
            advance(to: from)
        }
        driver.onAdvance = { [weak self] index in
            self?.advance(to: index)
        }
        // The driver finishing on its own ends the play: mirror
        // that into the player's state (a stored flag would
        // otherwise stay "playing" after the voice ends).
        driver.onFinished = { [weak self] in
            self?.isPlaying = false
            self?.onFinished?()
        }
        driver.play(from: currentTokenIdx)
        // Mirror the driver's real state: a driver may refuse to
        // start (the WPM driver at the last unit has nothing to
        // advance to), so the player is only playing when the
        // driver actually is — never "playing" with a dead driver.
        isPlaying = driver.isPlaying
    }

    /// Pause, keeping the cursor where it stopped. The next `play`
    /// resumes from the exact word, not the slide start.
    func pause() {
        driver?.pause()
        isPlaying = false
    }

    /// Stop and reset the cursor to the first word.
    func stop() {
        driver?.onAdvance = nil
        driver?.onFinished = nil
        driver?.stop()
        driver = nil
        isPlaying = false
        advance(to: 0)
    }

    /// Move the cursor (called by the driver via `onAdvance`).
    /// Clamped to the token list; notifies only when the word
    /// actually changes, so a repeated report of the same word
    /// does not re-trigger the highlight.
    func advance(to tokenIndex: Int) {
        guard !map.tokens.isEmpty else { return }
        let clamped = min(max(tokenIndex, 0), map.tokens.count - 1)
        guard clamped != currentTokenIdx else { return }
        currentTokenIdx = clamped
        onTokenIndexChanged?(clamped)
    }
}
