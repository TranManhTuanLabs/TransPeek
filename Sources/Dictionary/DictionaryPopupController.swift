import AppKit
import SwiftUI

/// Small floating popup browser for dictionary lookups (default mode,
/// Manh 2026-12-21): compact frame anchored beside the panel, like the
/// Cambridge dictionary extension popup. Temporary session: Esc, close
/// button, or Back ends it. Clicking outside keeps it open this round
/// (Manh 2026-12-21: keep-vs-close still to discuss, not settled).
@MainActor
final class DictionaryPopupController: NSObject, NSWindowDelegate {
    static let shared = DictionaryPopupController()

    /// Compact popup size; resizable by dragging edges.
    static let popupSize = NSSize(width: 440, height: 600)
    static let minimumSize = NSSize(width: 360, height: 420)

    private var panel: NSPanel?
    private var session: DictionarySession?

    // Shows the popup for a lookup, replacing any current session.
    func show(request: DictionaryLookupRequest, anchor: NSWindow?) {
        close()
        let session = DictionarySession(request: request)
        self.session = session
        let view = DictionaryLookupView(
            session: session,
            showsClose: true,
            onBack: { [weak self] in self?.close() },
            onClose: { [weak self] in self?.close() }
        )
        let panel = DictionaryPopupPanel(
            contentRect: NSRect(origin: .zero, size: Self.popupSize)
        )
        panel.contentView = NSHostingView(rootView: view)
        panel.delegate = self
        panel.onEscape = { [weak self] in self?.close() }
        self.panel = panel
        panel.setFrameOrigin(origin(anchoredTo: anchor))
        panel.makeKeyAndOrderFront(nil)
    }

    // Ends the session and hides the popup.
    func close() {
        session?.end()
        session = nil
        panel?.orderOut(nil)
        panel = nil
    }

    // Click outside keeps the popup open this round so the lookup is
    // not lost; keep-vs-close is an open decision (doc §4.9).

    // Titlebar close button ends the session too.
    func windowWillClose(_ notification: Notification) {
        session?.end()
        session = nil
        panel = nil
    }

    // Places the popup beside the panel, flipping side to stay on screen.
    private func origin(anchoredTo anchor: NSWindow?) -> NSPoint {
        let size = Self.popupSize
        guard let anchor else {
            let screen = NSScreen.main?.visibleFrame ?? .zero
            return NSPoint(
                x: screen.midX - size.width / 2,
                y: screen.midY - size.height / 2
            )
        }
        let frame = anchor.frame
        let screen = anchor.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? frame
        var x = frame.maxX + 8
        if x + size.width > screen.maxX {
            x = frame.minX - size.width - 8
        }
        x = min(max(x, screen.minX), max(screen.minX, screen.maxX - size.width))
        let y = min(
            max(frame.maxY - size.height, screen.minY),
            max(screen.minY, screen.maxY - size.height)
        )
        return NSPoint(x: x, y: y)
    }
}

/// Floating panel subclass so Esc closes the popup session.
final class DictionaryPopupPanel: NSPanel {
    var onEscape: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        level = .floating
        isReleasedWhenClosed = false
        minSize = DictionaryPopupController.minimumSize
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    // Esc ends the temporary session.
    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    override var canBecomeKey: Bool { true }
}
