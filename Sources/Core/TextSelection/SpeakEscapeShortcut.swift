import AppKit

/// Esc stops on-page speaking (Manh 2026-11-30): while a speak
/// session is live and the app being read is frontmost, Esc stops
/// the session and hides the indicator (same as an explicit stop:
/// the voice, the chain, the overlay and the indicator all end,
/// and a pending reminder may show). Only in that focus — Esc in
/// the Read window still closes the window, Esc in the panel does
/// nothing, and Esc in another app does nothing. There is no Space
/// shortcut (Space already belongs to the app being read).
final class SpeakEscapeShortcut {
    /// The controller whose session Esc stops.
    private weak var controller: ContinuousSpeakController?
    /// The global key monitor (nil when not installed).
    private var monitor: Any?

    init(controller: ContinuousSpeakController) {
        self.controller = controller
    }

    /// Install the global Esc monitor (lives for the app lifetime;
    /// it only acts while a session is live in the speaking app).
    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return } // Esc
            self?.handleEscape()
        }
    }

    /// Remove the global Esc monitor.
    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    /// Esc pressed: stop the session only when the condition holds.
    /// The controller is @MainActor, so the check hops there (the
    /// monitor's closure is nonisolated and cannot read it directly).
    private func handleEscape() {
        Task { @MainActor [weak self] in
            guard let self, let controller = self.controller else { return }
            guard Self.shouldStop(
                isActive: controller.isActive,
                speakingAppBundleID: controller.speakingAppBundleID,
                frontmostAppBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                appBundleID: Bundle.main.bundleIdentifier
            ) else { return }
            controller.stop()
        }
    }

    /// Pure stop condition (testable without a real monitor):
    /// a session must be live, the speaking app must be known and
    /// must NOT be this app itself (TransPeek's own Esc belongs to
    /// its windows), and it must be the frontmost app right now.
    static func shouldStop(
        isActive: Bool,
        speakingAppBundleID: String?,
        frontmostAppBundleID: String?,
        appBundleID: String?
    ) -> Bool {
        guard isActive else { return false }
        guard let speaking = speakingAppBundleID, !speaking.isEmpty else { return false }
        guard speaking != appBundleID else { return false }
        guard let frontmost = frontmostAppBundleID, !frontmost.isEmpty else { return false }
        return speaking == frontmost
    }
}
