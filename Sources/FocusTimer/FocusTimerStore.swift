import Defaults
import SwiftUI

/// What kind of focus reminder fired (Manh 2026-11-20, focus timer +
/// panel decor). `Equatable` so it can ride in `PanelRightRequest`
/// (which is `Equatable`) — the panel needs the kind to show the right
/// countdown-screen title after a reminder read.
enum FocusReminderKind: Equatable {
    /// A Pomodoro work interval ended (carries the work minutes, so the
    /// message names the real duration, not a hardcoded 25).
    case workBreak(minutes: Int)
    /// A 20-20-20 eye-rest interval ended.
    case eyeRest

    /// The text the reminder RSVP-reads.
    var message: String {
        switch self {
        case .workBreak(let minutes):
            return "You have read, worked, and sat for \(minutes) minutes continuously. Rest your eyes and brain. Stand up and walk around. Be more physically active."
        case .eyeRest:
            return "Rest your eyes. Look at something 20 feet away for 20 seconds."
        }
    }

    /// Title of the Rest window / reminder countdown.
    var title: String {
        switch self {
        case .workBreak: return "Take a break"
        case .eyeRest: return "Rest your eyes"
        }
    }

    /// Title of the system notification + in-panel banner when the
    /// reminder fires while reading (Manh 2026-11-20, 05:33) — names
    /// the real duration. English, like the rest of the UI (Manh
    /// 2026-11-11: English first, Vietnamese later).
    var notificationTitle: String {
        switch self {
        case .workBreak(let minutes):
            return "\(minutes) minutes of work done — time for a break"
        case .eyeRest:
            return "Time to rest your eyes (20-20-20)"
        }
    }
}

/// A break reminder waiting while the user reads (Manh 2026-11-20,
/// 05:33). `countdownSeconds` is the rest countdown shown after the
/// reminder read finishes.
struct PendingReminder {
    let kind: FocusReminderKind
    let countdownSeconds: Int
}

/// A request to show text reading in panel right (Manh 2026-11-20).
/// Set by the timer when a reminder fires with destination Right Panel;
/// `PopupView` observes it, switches to the Fast Read tab, and starts
/// the read. `countdownSeconds` is the rest countdown shown after the
/// read finishes (`nil` = a plain read, no countdown). `kind` is which
/// reminder fired (`nil` = a plain read) — the countdown screen shows
/// its title (`FocusReminderKind.title`), so the title always matches
/// the reminder that fired, never a hardcoded string.
struct PanelRightRequest: Equatable {
    let text: String
    let countdownSeconds: Int?
    // No default (Manh 2026-11-20, CI #298 fix): a defaulted `= nil`
    // here made the compiler reject the explicit `kind:` at the
    // reminder call site ("extra argument", CI #298), so `kind` is
    // required and BOTH call sites pass it explicitly — `nil` for a
    // plain read, the reminder kind for a reminder read.
    let kind: FocusReminderKind?
}

/// Pomodoro phase (STANDARD logic, Manh 2026-11-20, 04:08): Work /
/// Rest, long break after 4 focus cycles.
enum FocusPomodoroPhase {
    case idle
    case focus
    case rest
    case longBreak

    var displayName: String {
        switch self {
        case .idle: return "Ready"
        case .focus: return "Focus"
        case .rest: return "Rest"
        case .longBreak: return "Long break"
        }
    }
}

/// Owns the focus timer + rest-eyes timer and routes their reminders
/// (Manh 2026-11-20, focus timer + panel decor). One store for the app
/// (created by `AppDelegate`, passed to the panel controller): the
/// panel-left card, the panel-right reading view, and the Rest window
/// all read the same state, so a reminder fired while the panel is
/// hidden still finds its way to the right place.
///
/// Timers tick once a second from a single `Task` (no `Timer`
/// publisher — the task stops itself when nothing runs, so there is
/// no runloop timer left behind). The Pomodoro and the 20-20-20 eye
/// timer run independently: either can fire while the other runs.
@MainActor
final class FocusTimerStore: ObservableObject {
    /// 20-20-20 rule (fixed — the rule is the point, no picker):
    /// every 20 min, rest the eyes for 20 s.
    static let eyeRestIntervalSeconds = 20 * 60
    static let eyeRestCountdownSeconds = 20

    /// Called when a reminder must be shown in panel right and the
    /// panel may be hidden (set by `AppDelegate`): brings the panel
    /// forward; `PopupView` switches to the Fast Read tab from the
    /// pending `panelRightRequest`.
    var onShowPanel: (() -> Void)?
    /// Called when a normal panel read finishes and the 6s auto-exit
    /// fires (set by `AppDelegate`): unpins and dismisses the panel.
    var onDismissPanel: (() -> Void)?

    // MARK: - Pomodoro

    @Published var pomodoroPhase: FocusPomodoroPhase = .idle
    @Published var pomodoroRunning = false
    @Published var pomodoroRemainingSeconds = Defaults[.focusWorkMinutes] * 60
    /// Focus intervals finished in the current round (resets after a
    /// long break).
    @Published var completedFocusCycles = 0

    // MARK: - Rest eyes (20-20-20)

    @Published var eyeRestRunning = false
    @Published var eyeRestRemainingSeconds = eyeRestIntervalSeconds

    // MARK: - Panel-right reading

    /// Pending request to read in panel right (consumed by `PopupView`).
    @Published var panelRightRequest: PanelRightRequest?
    /// Pending request to open the panel on the LEFT tab (consumed by
    /// `PopupView`; set by the menubar "Focus & Rest" item, Manh
    /// 2026-11-20, 19:22). Same pattern as `panelRightRequest`, but no
    /// payload — there is no text to read, just the tab to show. The
    /// view clears it when it consumes it.
    @Published var panelLeftRequest = false
    /// A break reminder that fired while the user was reading and is
    /// waiting (Manh 2026-11-20, 05:33). Shown as a banner + system
    /// notification + dot on the Focus-Rest card; shows automatically
    /// when the read stops. A second reminder firing while one waits
    /// replaces it (latest wins — the earlier one was already notified).
    @Published var pendingReminder: PendingReminder?
    /// Called when a reminder fires while reading (set by AppDelegate):
    /// the store does not own UserNotifications.
    var onNotifyReminder: ((FocusReminderKind) -> Void)?
    /// Whether the Fast Read window is open (set by AppDelegate — it
    /// owns the window controller). Asked at fire time; no observation.
    var isFastReadWindowOpen: (() -> Bool)?
    /// Whether an on-page listen is live (set by AppDelegate — it owns
    /// the chaining controller). Asked at fire time; no observation.
    /// True while a click-to-listen / Step 2 session exists, playing OR
    /// paused — the session ends (and this turns false) when the
    /// indicator hides or the session is stopped. Without it the
    /// reminder fired while listening on the page ran at once and stole
    /// the listen, with no conflict notification (Manh 2026-11-27).
    var isSpeakingOnPage: (() -> Bool)?
    /// Snooze task ("Snooze 5 min") — cancelled when the pending
    /// reminder shows or is replaced.
    private var snoozeTask: Task<Void, Never>?
    /// View model of the read currently running in panel right (`nil`
    /// = the panel shows the demo instead). Lives here — not in
    /// `PopupView` — because the panel view tree is rebuilt on every
    /// show, and a reminder fired while the panel is hidden must still
    /// have a view model waiting when the panel opens.
    @Published var panelReadingViewModel: RSVPViewModel?
    /// Rest countdown (seconds) shown in panel right after a reminder
    /// read finishes (`nil` = no countdown running).
    @Published var panelReminderCountdown: Int?
    /// Rest seconds for the current panel read (`nil` = plain read).
    private var panelReadingCountdownSeconds: Int?
    /// Which reminder the current panel read is (`nil` = plain read).
    /// Set together with `panelReadingCountdownSeconds` when a
    /// reminder read starts; the countdown screen shows this kind's
    /// title (`FocusReminderKind.title`), so the title always matches
    /// the reminder that fired — never a hardcoded string.
    @Published var panelReadingReminderKind: FocusReminderKind?

    private let restWindowController = RestWindowController()
    /// The shared TTS coordinator (Manh 2026-11-23): set by AppDelegate
    /// and forwarded to the Rest window, so its speaker button can read
    /// the reminder aloud (reminder speaker, separate from Read since
    /// 2026-12-18). Without it the Rest window has no TTS and the
    /// button stays hidden.
    var ttsCoordinator: TTSCoordinator? {
        didSet { restWindowController.ttsCoordinator = ttsCoordinator }
    }
    private var tickerTask: Task<Void, Never>?
    private var tickerToken = 0
    private var panelCountdownTask: Task<Void, Never>?
    /// Auto-exit timer after a normal panel read finishes (Manh
    /// 2026-12-03): fires 6s after `isFinished`, dismissed via
    /// `onDismissPanel`. Cancelled on any interaction or read stop.
    private var panelAutoExitTask: Task<Void, Never>?

    // MARK: - Pomodoro controls

    /// Start a focus interval, or pause / resume the current one.
    func togglePomodoro() {
        if pomodoroPhase == .idle {
            pomodoroPhase = .focus
            pomodoroRemainingSeconds = Defaults[.focusWorkMinutes] * 60
            pomodoroRunning = true
        } else {
            pomodoroRunning.toggle()
        }
        if pomodoroRunning { ensureTicker() }
    }

    /// Auto start focus (Manh 2026-11-20, 09:47): when the
    /// "Auto start focus" toggle is ON, the focus timer starts on
    /// its own at app launch — exactly as if the user pressed Start
    /// (same full Work interval, same ticker). Only starts from idle:
    /// if a session is already running (or paused mid-interval) it
    /// does nothing, so it can never restart or double-start a
    /// session. Called once from `AppDelegate` at launch; turning
    /// the toggle on later does not start a session by itself.
    func autoStartFocusIfEnabled() {
        guard Defaults[.focusAutoStart],
              pomodoroPhase == .idle,
              !pomodoroRunning
        else { return }
        togglePomodoro()
    }

    /// Back to idle — a fresh start, so the cycle count resets too.
    func resetPomodoro() {
        pomodoroRunning = false
        pomodoroPhase = .idle
        completedFocusCycles = 0
        pomodoroRemainingSeconds = Defaults[.focusWorkMinutes] * 60
    }

    /// Start the next focus interval on its own (continuous mode,
    /// Manh 2026-11-20, 07:12): full work time, still running — the
    /// ticker keeps ticking, so the new interval counts down at once.
    /// The reminder flow is untouched: a work interval ending still
    /// fires its reminder first (notify-if-reading, show-if-not),
    /// and only then does the rest count down.
    private func startNextFocus() {
        pomodoroPhase = .focus
        pomodoroRemainingSeconds = Defaults[.focusWorkMinutes] * 60
        pomodoroRunning = true
    }

    // MARK: - Rest-eyes controls

    /// Start / stop the 20-20-20 reminders (independent of Pomodoro).
    func toggleEyeRest() {
        eyeRestRunning.toggle()
        if eyeRestRunning {
            if eyeRestRemainingSeconds <= 0 {
                eyeRestRemainingSeconds = Self.eyeRestIntervalSeconds
            }
            ensureTicker()
        }
    }

    /// Reset the rest-eyes timer: stop it and re-arm the full
    /// 20-minute interval (mirrors the Focus Reset row).
    func resetEyeRest() {
        eyeRestRunning = false
        eyeRestRemainingSeconds = Self.eyeRestIntervalSeconds
    }

    /// Try Now (Focus): preview the work-break reminder at once with
    /// the current settings, without touching the running schedule,
    /// phase, countdown, or any pending reminder.
    func previewFocusReminder() {
        showReminder(
            .workBreak(minutes: Defaults[.focusWorkMinutes]),
            countdownSeconds: Defaults[.focusRestMinutes] * 60,
            clearPending: false
        )
    }

    /// Try Now (Rest eyes): preview the eye-rest reminder at once,
    /// without touching the running eye-rest schedule.
    func previewEyeRestReminder() {
        showReminder(
            .eyeRest,
            countdownSeconds: Self.eyeRestCountdownSeconds,
            clearPending: false
        )
    }

    // MARK: - Timer engine

    private func ensureTicker() {
        guard tickerTask == nil else { return }
        tickerToken += 1
        let token = tickerToken
        tickerTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                self.tick()
                if !self.pomodoroRunning && !self.eyeRestRunning { break }
            }
            // Only clear our own slot: a newer ticker may have started
            // while this one was exiting (see ensureTicker's guard).
            if self.tickerToken == token {
                self.tickerTask = nil
            }
        }
    }

    private func tick() {
        if pomodoroRunning {
            if pomodoroRemainingSeconds > 0 {
                pomodoroRemainingSeconds -= 1
            }
            if pomodoroRemainingSeconds == 0 {
                pomodoroIntervalEnded()
            }
        }
        if eyeRestRunning {
            if eyeRestRemainingSeconds > 0 {
                eyeRestRemainingSeconds -= 1
            }
            if eyeRestRemainingSeconds == 0 {
                eyeRestRemainingSeconds = Self.eyeRestIntervalSeconds
                fireReminder(.eyeRest, countdownSeconds: Self.eyeRestCountdownSeconds)
            }
        }
    }

    private func pomodoroIntervalEnded() {
        switch pomodoroPhase {
        case .focus:
            completedFocusCycles += 1
            let isLongBreak = completedFocusCycles % 4 == 0
            let restMinutes = isLongBreak
                ? Defaults[.focusLongBreakMinutes]
                : Defaults[.focusRestMinutes]
            fireReminder(
                .workBreak(minutes: Defaults[.focusWorkMinutes]),
                countdownSeconds: restMinutes * 60
            )
            // The rest counts down on its own; the user pauses it from
            // the card if needed.
            pomodoroPhase = isLongBreak ? .longBreak : .rest
            pomodoroRemainingSeconds = restMinutes * 60
        case .rest:
            // Continuous mode (Manh 2026-11-20, 07:12; default ON,
            // Manh 2026-11-20, 07:25): the next focus starts on its
            // own; OFF waits for a manual start, as before.
            if Defaults[.focusRepeatAutomatically] {
                startNextFocus()
            } else {
                pomodoroPhase = .idle
                pomodoroRunning = false
                pomodoroRemainingSeconds = Defaults[.focusWorkMinutes] * 60
            }
        case .longBreak:
            completedFocusCycles = 0
            if Defaults[.focusRepeatAutomatically] {
                startNextFocus()
            } else {
                pomodoroPhase = .idle
                pomodoroRunning = false
                pomodoroRemainingSeconds = Defaults[.focusWorkMinutes] * 60
            }
        case .idle:
            break
        }
    }

    /// Route a reminder to its destination (Manh 2026-11-20, 04:44):
    /// the "Run reminder in:" setting applies ONLY to the reminder —
    /// Fast Read has its OWN separate setting ("Run FastRead in:",
    /// Manh 2026-11-20, 05:27), so this never touches Fast Read.
    ///
    /// If the user is actively reading (Manh 2026-11-20, 05:33), what
    /// happens depends on "When a reminder fires while reading:"
    /// (Manh 2026-11-27): "Notification only" (default) — the
    /// reminder does NOT steal the read, it waits as `pendingReminder`
    /// (banner + system notification + dot on the Focus-Rest card) and
    /// shows automatically when the read stops; "Run now" — it shows
    /// at once even mid-read, per "Run reminder in:". When the user is
    /// NOT reading the reminder always shows right away, whatever the
    /// option says.
    private func fireReminder(_ kind: FocusReminderKind, countdownSeconds: Int) {
        if isReading, Defaults[.focusReminderWhileReading] == .notificationOnly {
            pendingReminder = PendingReminder(kind: kind, countdownSeconds: countdownSeconds)
            onNotifyReminder?(kind)
        } else {
            showReminder(kind, countdownSeconds: countdownSeconds)
        }
    }

    /// Whether the user is actively reading (Manh 2026-11-20, 05:33;
    /// on-page listen added Manh 2026-11-27): a panel read is running,
    /// the Fast Read window is open, or an on-page listen is live
    /// (click-to-listen / Step 2 chain, playing or paused). The window
    /// and listen sides are asked via `isFastReadWindowOpen` /
    /// `isSpeakingOnPage` (set by AppDelegate — it owns the window
    /// controller and the chaining controller); the panel side is this
    /// store's own state.
    private var isReading: Bool {
        panelReadingViewModel != nil || (isFastReadWindowOpen?() ?? false) || (isSpeakingOnPage?() ?? false)
    }

    /// Show a reminder now, per the "Run reminder in:" setting. Clears
    /// any pending reminder (and a snooze) FIRST, so a panel read
    /// started from here never re-triggers the pending show.
    private func showReminder(
        _ kind: FocusReminderKind,
        countdownSeconds: Int,
        clearPending: Bool = true
    ) {
        // A Try Now preview passes clearPending: false so a waiting
        // reminder and its snooze survive the preview untouched.
        if clearPending {
            pendingReminder = nil
            snoozeTask?.cancel()
            snoozeTask = nil
        }
        switch Defaults[.focusReminderDestination] {
        case .newWindow:
            restWindowController.show(
                text: kind.message,
                countdownSeconds: countdownSeconds,
                title: kind.title
            )
        case .rightPanel:
            panelRightRequest = PanelRightRequest(
                text: kind.message,
                countdownSeconds: countdownSeconds,
                kind: kind
            )
            onShowPanel?()
        }
    }

    /// "Take a break" (Manh 2026-11-20, 05:33): the user explicitly
    /// takes the break now — show the pending reminder at once, even
    /// mid-read.
    func takePendingBreakNow() {
        guard let pending = pendingReminder else { return }
        showReminder(pending.kind, countdownSeconds: pending.countdownSeconds)
    }

    /// "Snooze 5 min" (Manh 2026-11-20, 05:33): keep the reminder
    /// pending and fire it again in 5 minutes — it notifies again if
    /// the user is still reading, or shows directly if not.
    func snoozePendingReminder() {
        guard pendingReminder != nil else { return }
        snoozeTask?.cancel()
        snoozeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: .seconds(5 * 60))
            guard !Task.isCancelled else { return }
            self.snoozeTask = nil
            guard let pending = self.pendingReminder else { return }
            self.fireReminder(pending.kind, countdownSeconds: pending.countdownSeconds)
        }
    }

    /// The Fast Read window closed (Manh 2026-11-20, 05:33): if a
    /// reminder waited while the user read there, show it now.
    func fastReadWindowClosed() {
        guard let pending = pendingReminder else { return }
        showReminder(pending.kind, countdownSeconds: pending.countdownSeconds)
    }

    /// The on-page listen session ended (Manh 2026-11-27 19:38 —
    /// "Nghe hết unit → reminder chờ tự hiện"): if a reminder waited
    /// while the user listened, show it now. The controller only calls
    /// this for a real end (the unit finished on its own, or the
    /// session was stopped) — never when a new listen replaces the old
    /// one or another surface cut the listen short — and this still
    /// checks `!isReading`, so a Read that started in the meantime
    /// wins and the reminder keeps waiting until that Read ends.
    func onPageListenEnded() {
        guard let pending = pendingReminder, !isReading else { return }
        showReminder(pending.kind, countdownSeconds: pending.countdownSeconds)
    }

    // MARK: - Panel-right reading

    /// Start reading `text` in panel right (called by `PopupView`
    /// when it consumes a `panelRightRequest`, and by the panel-right
    /// "FastRead Lite" button). Starts playing at once — a reminder
    /// must read itself, and a manual panel read is started by an
    /// explicit tap, so there is nothing to wait for. When the read
    /// finishes, the panel shows `countdownSeconds` (if any) and then
    /// returns to the demo. `kind` is which reminder fired (`nil` =
    /// a plain read) — kept so the countdown screen can show its
    /// title; a plain read has no kind and no countdown.
    func startPanelReading(text: String, countdownSeconds: Int? = nil, kind: FocusReminderKind? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // A new read replaces the old one — the user is still reading,
        // just different text, so a pending reminder keeps waiting
        // (Manh 2026-11-20, 05:33).
        stopPanelReading(showPending: false)
        // A reminder read in Lite uses the reminder profile (own
        // WPM presets, voice rate, speaker); a plain read uses Read.
        let isReminder = kind != nil
        let viewModel = RSVPViewModel(
            text: trimmed,
            wpm: isReminder ? Defaults[.restWPM] : Defaults[.rsvpWPM],
            chunkSize: Defaults[.rsvpChunkSize],
            fontSize: Double(Defaults[.rsvpFontSize]),
            contextSizeRatio: Defaults[.rsvpContextSizeRatio],
            colorScheme: Defaults[.rsvpColorScheme],
            contextDisplayStyle: Defaults[.rsvpContextDisplayStyle],
            autoPlay: true,
            // Reading style + text highlight (Manh 2026-11-21): the
            // reader's persisted picks, so the Lite read keeps the
            // style it was left in.
            readingStyle: Defaults[.rsvpReadingStyle],
            highlightCurrentText: Defaults[.rsvpHighlightCurrentText],
            speedProfile: isReminder ? .rest : .read
        )
        panelReadingCountdownSeconds = countdownSeconds
        // The kind rides with the countdown (both set here, cleared
        // together in `stopPanelReading`) — the countdown screen reads
        // its title from here, so it always matches the reminder.
        panelReadingReminderKind = kind
        panelReadingViewModel = viewModel
        viewModel.play()
    }

    /// Stop a panel read (panel dismissed, read finished its countdown,
    /// or a new read replaces it). When the read ends for real
    /// (`showPending`, the default), a reminder that waited while
    /// reading shows automatically (Manh 2026-11-20, 05:33). A new
    /// read replacing the old one passes `false` — the user is still
    /// reading, so the reminder keeps waiting.
    func stopPanelReading(showPending: Bool = true) {
        panelCountdownTask?.cancel()
        panelCountdownTask = nil
        panelAutoExitTask?.cancel()
        panelAutoExitTask = nil
        panelReminderCountdown = nil
        panelReadingCountdownSeconds = nil
        panelReadingReminderKind = nil
        panelRightRequest = nil
        panelReadingViewModel?.pause()
        panelReadingViewModel = nil
        if showPending, let pending = pendingReminder {
            showReminder(pending.kind, countdownSeconds: pending.countdownSeconds)
        }
    }

    /// Start the rest countdown after a reminder read finishes
    /// (called by the panel-right view when it sees `isFinished`).
    /// Celebration first (Manh 2026-12-03): the reader stays visible
    /// showing congratulations + confetti for 5s, then the countdown
    /// screen replaces it. At zero the panel returns to the demo.
    func startPanelReminderCountdown() {
        guard panelReminderCountdown == nil,
              let seconds = panelReadingCountdownSeconds, seconds > 0
        else { return }
        panelCountdownTask?.cancel()
        panelCountdownTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // Wait out the confetti burst before switching screens.
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            // A replay, a new read, or a panel close during the 5s
            // clears the countdown seconds / finished flag, so do
            // not show the countdown afterwards.
            guard self.panelReminderCountdown == nil,
                  let seconds = self.panelReadingCountdownSeconds, seconds > 0,
                  self.panelReadingViewModel?.isFinished == true
            else { return }
            self.panelReminderCountdown = seconds
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                guard let current = self.panelReminderCountdown else { break }
                if current <= 1 {
                    self.stopPanelReading()
                    break
                }
                self.panelReminderCountdown = current - 1
            }
        }
    }

    /// Cancel a pending rest countdown (replay during the 5s
    /// celebration). Only the pre-countdown delay is cancellable;
    /// once the countdown is running, its tick task must keep ticking.
    func cancelPanelReminderCountdown() {
        guard panelReminderCountdown == nil else { return }
        panelCountdownTask?.cancel()
        panelCountdownTask = nil
    }

    /// Auto-exit after a normal panel read finishes (Manh 2026-12-03):
    /// 6s to see the congratulations + share + confetti, then dismiss
    /// the panel via `onDismissPanel`. Reminder reads never reach here
    /// (`panelReadingCountdownSeconds` is set — they show the rest
    /// countdown instead). Any interaction cancels it (see below).
    func schedulePanelAutoExit() {
        guard panelReadingCountdownSeconds == nil,
              panelReadingViewModel?.isFinished == true
        else { return }
        panelAutoExitTask?.cancel()
        panelAutoExitTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self else { return }
            self.panelAutoExitTask = nil
            self.onDismissPanel?()
        }
    }

    /// Cancel a pending panel auto-exit (replay, tap, or read stop).
    func cancelPanelAutoExit() {
        panelAutoExitTask?.cancel()
        panelAutoExitTask = nil
    }

    // MARK: - Formatting

    /// "24:59" for a countdown, "5:00" for five minutes.
    static func mmss(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        return "\(clamped / 60):\(String(format: "%02d", clamped % 60))"
    }
}

