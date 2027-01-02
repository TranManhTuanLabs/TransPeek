import AppKit
import Defaults
import SwiftUI

/// Small floating popup browser for dictionary lookups (default mode,
/// Manh 2026-12-21): compact frame anchored beside the panel, like the
/// Cambridge dictionary extension popup. Temporary session: Esc, close
/// button, or Back ends it. Clicking outside keeps it open this round
/// (Manh 2026-12-21: keep-vs-close still to discuss, not settled).
@MainActor
final class DictionaryPopupController: NSObject, NSWindowDelegate {
    static let shared = DictionaryPopupController()

    /// First-open popup size: the All-in-One Cambridge Dictionary
    /// extension's fixed 500×610 (Manh 2026-12-21), not the panel size.
    nonisolated static let defaultPopupSize = NSSize(width: 500, height: 610)
    nonisolated static let minimumSize = NSSize(width: 360, height: 420)

    // Pure size calculation, callable from tests without the main actor.
    nonisolated static func clampedSize(_ size: NSSize, screenSize: NSSize) -> NSSize {
        NSSize(
            width: min(max(size.width, minimumSize.width), max(minimumSize.width, screenSize.width)),
            height: min(max(size.height, minimumSize.height), max(minimumSize.height, screenSize.height))
        )
    }

    // Size to open with: the user's last dragged size, clamped.
    private func rememberedSize(anchor: NSWindow?) -> NSSize {
        let screen = anchor?.screen?.visibleFrame.size
            ?? NSScreen.main?.visibleFrame.size
            ?? Self.defaultPopupSize
        return Self.clampedSize(
            NSSize(
                width: Defaults[.dictionaryPopupWidth],
                height: Defaults[.dictionaryPopupHeight]
            ),
            screenSize: screen
        )
    }

    // Persists the current popup size for the next session.
    private func rememberSize() {
        guard let panel else { return }
        Defaults[.dictionaryPopupWidth] = panel.frame.width
        Defaults[.dictionaryPopupHeight] = panel.frame.height
    }

    private var panel: NSPanel?
    private var session: DictionarySession?
    // Popup pin is session-only, independent of panel pin (2027-01-02).
    private var isPinned = false
    private var outsideClickMonitor: Any?

    // Shows the popup for a lookup, replacing any current session.
    func show(
        request: DictionaryLookupRequest, anchor: NSWindow?,
        quickTranslate: (@MainActor (String) async throws -> String)? = nil
    ) {
        close()
        isPinned = false
        let session = DictionarySession(request: request)
        // Quick panel on selection inside the popup (doc §5).
        if let quickTranslate {
            session.onSelectionChange = { text, rect, webView in
                QuickPanelSelection.handle(
                    text: text, pageRect: rect, webView: webView,
                    translate: quickTranslate
                )
            }
        }
        self.session = session
        let view = DictionaryPopupRootView(
            session: session,
            onClose: { [weak self] in self?.close() },
            onResetFrame: { [weak self] in self?.resetFrameSize() },
            isPinned: { [weak self] in self?.isPinned ?? false },
            onTogglePin: { [weak self] in self?.isPinned.toggle() }
        )
        let size = rememberedSize(anchor: anchor)
        let panel = DictionaryPopupPanel(
            contentRect: NSRect(origin: .zero, size: size)
        )
        panel.contentView = NSHostingView(rootView: view)
        // Frame size matches the extension size exactly, titlebar included.
        panel.setFrame(NSRect(origin: .zero, size: size), display: false)
        panel.delegate = self
        panel.onEscape = { [weak self] in self?.close() }
        self.panel = panel
        panel.setFrameOrigin(origin(anchoredTo: anchor, size: size))
        // Show immediately in front, even while the accessory app is
        // inactive (#541: it only appeared after opening Settings).
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        // Unpinned: outside click closes; pinned keeps popup for copying.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            guard let self, !self.isPinned, UserDefaults.standard.bool(forKey: "transpeek_outsideClickHideBoth"), !UserDefaults.standard.bool(forKey: "transpeek_dictionaryPopupAlwaysKeepOpen"), let panel = self.panel else { return }
            if !panel.frame.contains(NSEvent.mouseLocation) {
                self.close()
            }
        }
    }

    // Reset popup frame to the 500x610 default and forget dragged size.
    private func resetFrameSize() {
        guard let panel else { return }
        Defaults[.dictionaryPopupWidth] = Self.defaultPopupSize.width
        Defaults[.dictionaryPopupHeight] = Self.defaultPopupSize.height
        var frame = panel.frame
        frame.origin.y += frame.height - Self.defaultPopupSize.height
        frame.size = Self.defaultPopupSize
        panel.setFrame(frame, display: true, animate: true)
    }

    // Outside-click pair logic: popup visible + unpinned closes first.
    var isVisibleForOutsideClick: Bool { panel != nil }
    func closeForOutsideClickIfUnpinned() -> Bool {
        guard panel != nil, !isPinned,
              !UserDefaults.standard.bool(forKey: "transpeek_dictionaryPopupAlwaysKeepOpen")
        else { return false }
        close()
        return true
    }

    // Ends the session and hides the popup.
    func close() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
        isPinned = false
        QuickPanelController.shared.hide()
        rememberSize()
        session?.end()
        session = nil
        panel?.orderOut(nil)
        panel = nil
    }

    // Click outside keeps the popup open this round so the lookup is
    // not lost; keep-vs-close is an open decision (doc §4.9).

    // Titlebar close button ends the session too.
    func windowWillClose(_ notification: Notification) {
        rememberSize()
        session?.end()
        session = nil
        panel = nil
    }

    // Dragging an edge remembers the new size immediately.
    func windowDidResize(_ notification: Notification) {
        rememberSize()
    }

    // Places the popup beside the panel, flipping side to stay on screen.
    private func origin(anchoredTo anchor: NSWindow?, size: NSSize) -> NSPoint {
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
        // NSPanel defaults to hiding while the app is inactive; the
        // accessory app is inactive when clicking from the float panel,
        // so the popup stayed hidden until Settings activated the app.
        hidesOnDeactivate = false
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


/// Popup root: lookup surface + bottom dictionary link bar, so the
/// same word can be checked in another dictionary without closing
/// (In app parity, Manh 2027-01-01).
private struct DictionaryPopupRootView: View {
    @ObservedObject var session: DictionarySession
    let onClose: () -> Void
    let onResetFrame: () -> Void
    let isPinned: () -> Bool
    let onTogglePin: () -> Void
    @State private var activeLinkName: String?
    @State private var pinned = false
    @AppStorage("transpeek_dictionaryPopupAlwaysKeepOpen") private var alwaysKeepOpen = false

    var body: some View {
        VStack(spacing: 0) {
            DictionaryLookupView(
                session: session,
                showsClose: true,
                onClose: onClose,
                leadingAccessory: AnyView(
                    HStack(spacing: 6) {
                    Button {
                        onTogglePin()
                        pinned = isPinned()
                    } label: {
                        Image(systemName: pinned || alwaysKeepOpen ? "pin.fill" : "pin")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(alwaysKeepOpen)
                    .help(pinned ? "Unpin popup" : "Pin popup")
                    // Decor pin copy (TTS branch): orange on pale circle.
                    Image(systemName: pinned || alwaysKeepOpen ? "pin.fill" : "pin")
                        .foregroundStyle(Color.orange)
                        .padding(4)
                        .background(Color.orange.opacity(0.12), in: Circle())
                    }
                ),
                onResetFrame: onResetFrame
            )
            .layoutPriority(1)
            Divider().padding(.horizontal, 12)
            DictionaryBarView(
                lookupText: session.request.word,
                onOpenInApp: { request in
                    activeLinkName = request.linkName
                    session.switchTo(request)
                },
                activeLinkName: activeLinkName ?? session.request.linkName,
                forceInApp: true
            )
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 8)
        }
        .onAppear { activeLinkName = session.request.linkName }
    }
}
