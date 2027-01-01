import AppKit
import SwiftUI

/// Quick panel errors shown as bubble text (only content allowed).
enum QuickPanelError: LocalizedError {
    case noSourceEnabled
    var errorDescription: String? {
        String(localized: "No translation source enabled.")
    }
}

/// Quick panel / instantly translate (doc §5, Manh 2026-12-22): a small
/// blue chat bubble showing only the translated target text, modelled on
/// ENVI's blue hover panel (measured: max-width 200 shrink-wrap, 14pt
/// centred black text on #e6f9ff, padding 4×8, radius 4, arrow #b3ecff
/// 12.8×6.4, fade 0.15s). Separate reusable module: callers pass selected
/// text, its screen rect, and a translate closure; this module owns
/// presentation and dismissal. No buttons, no links, no hover.
@MainActor
final class QuickPanelController {
    static let shared = QuickPanelController()

    // ENVI measured constants (doc §5.3).
    static let maxWidth: CGFloat = 200
    static let horizontalPadding: CGFloat = 8
    static let verticalPadding: CGFloat = 4
    static let fontSize: CGFloat = 14
    static let lineHeight: CGFloat = 21 // 14 × 1.5
    static let arrowWidth: CGFloat = 12.8
    static let arrowHeight: CGFloat = 6.4
    static let maxBodyHeight: CGFloat = 240 // scroll inside past this

    private var panel: NSPanel?
    private var task: Task<Void, Never>?
    private var monitors: [Any] = []
    private var generation = 0

    // Pure sizing: shrink-wrap width to text, cap at 200; height by lines.
    static func bodySize(for text: String) -> NSSize {
        let font = NSFont.systemFont(ofSize: fontSize)
        let maxTextWidth = maxWidth - horizontalPadding * 2
        let bounds = (text as NSString).boundingRect(
            with: NSSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font]
        )
        let lines = max(1, Int(ceil(bounds.height / lineHeight)))
        let width = min(maxWidth, ceil(bounds.width) + horizontalPadding * 2)
        let height = min(maxBodyHeight, CGFloat(lines) * lineHeight + verticalPadding * 2)
        return NSSize(width: max(width, 32), height: height)
    }

    // Pure placement: above selection, flip below near top edge, clamp x.
    static func placement(
        bodySize: NSSize, selection: NSRect, screen: NSRect
    ) -> (origin: NSPoint, arrowOnTop: Bool, arrowCenterX: CGFloat) {
        let totalHeight = bodySize.height + arrowHeight
        let gap: CGFloat = 2
        var arrowOnTop = false
        var y = selection.maxY + gap // above (AppKit y grows up)
        if y + totalHeight > screen.maxY {
            arrowOnTop = true
            y = selection.minY - gap - totalHeight
        }
        y = min(max(y, screen.minY), max(screen.minY, screen.maxY - totalHeight))
        var x = selection.midX - bodySize.width / 2
        x = min(max(x, screen.minX + 5), max(screen.minX + 5, screen.maxX - 5 - bodySize.width))
        let arrowX = min(max(selection.midX - x, 12), max(12, bodySize.width - 12))
        return (NSPoint(x: x, y: y), arrowOnTop, arrowX)
    }

    // First enabled source wins; nil when none enabled.
    static func firstSourceID(from orderedIDs: [String]) -> String? {
        orderedIDs.first
    }

    // Shows the bubble for a selection and translates with one source.
    func show(
        text: String,
        selectionScreenRect: NSRect,
        translate: @escaping @MainActor (String) async throws -> String
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { hide(); return }
        generation += 1
        let gen = generation
        present(body: "…", selection: selectionScreenRect)
        task?.cancel()
        task = Task { [weak self] in
            do {
                let result = try await translate(trimmed)
                guard let self, gen == generation, !Task.isCancelled else { return }
                present(body: result, selection: selectionScreenRect)
            } catch {
                guard let self, gen == generation, !Task.isCancelled else { return }
                present(body: error.localizedDescription, selection: selectionScreenRect)
            }
        }
    }

    // Hides the bubble and cancels any in-flight translation.
    func hide() {
        generation += 1
        task?.cancel()
        task = nil
        removeMonitors()
        guard let panel else { return }
        self.panel = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 0
        } completionHandler: {
            panel.orderOut(nil)
        }
    }

    // Builds/replaces the bubble window for one body text.
    private func present(body: String, selection: NSRect) {
        let size = Self.bodySize(for: body)
        let screen = NSScreen.screens.first { $0.frame.intersects(selection) }?.visibleFrame
            ?? NSScreen.main?.visibleFrame ?? selection
        let place = Self.placement(bodySize: size, selection: selection, screen: screen)
        let total = NSSize(width: size.width, height: size.height + Self.arrowHeight)
        let view = QuickPanelBubbleView(
            text: body, bodySize: size,
            arrowOnTop: place.arrowOnTop, arrowCenterX: place.arrowCenterX
        )
        let panel = self.panel ?? makePanel()
        panel.setContentSize(total)
        panel.contentView = NSHostingView(rootView: view)
        panel.setFrameOrigin(place.origin)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }
        self.panel = panel
        installMonitors()
    }

    // Non-activating floating panel; never steals focus from dictionary.
    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true // display only, like ENVI
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }

    // Click outside or Esc dismisses; deselect arrives via selection hook.
    private func installMonitors() {
        guard monitors.isEmpty else { return }
        if let click = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown],
            handler: { [weak self] _ in
                Task { @MainActor in self?.hide() }
            }
        ) { monitors.append(click) }
        if let key = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            if event.keyCode == 53 { // Esc
                Task { @MainActor in self?.hide() }
            }
            return event
        }) { monitors.append(key) }
    }

    // Removes dismissal monitors when hidden.
    private func removeMonitors() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
    }
}

/// Bubble body + chat arrow, drawn as one shape (doc §5.3).
struct QuickPanelBubbleView: View {
    let text: String
    let bodySize: NSSize
    let arrowOnTop: Bool
    let arrowCenterX: CGFloat

    var body: some View {
        // Fixed top-leading anchor: offsets place body/arrow in both flips,
        // so the triangle stays inside the panel (#541: bottom anchor hid it).
        ZStack(alignment: .topLeading) {
            // Body: light blue, radius 4, centred 14pt text, scroll if tall.
            ScrollView {
                Text(text)
                    .font(.system(size: QuickPanelController.fontSize))
                    .lineSpacing(QuickPanelController.lineHeight - QuickPanelController.fontSize)
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, QuickPanelController.horizontalPadding)
                    .padding(.vertical, QuickPanelController.verticalPadding)
            }
            .frame(width: bodySize.width, height: bodySize.height)
            .background(Color(red: 0.902, green: 0.976, blue: 1.0)) // #e6f9ff
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .offset(y: arrowOnTop ? QuickPanelController.arrowHeight : 0)
            // Arrow: #b3ecff, pointing at the selection.
            QuickPanelArrow(pointingUp: arrowOnTop)
                .fill(Color(red: 0.702, green: 0.925, blue: 1.0)) // #b3ecff
                .frame(
                    width: QuickPanelController.arrowWidth,
                    height: QuickPanelController.arrowHeight
                )
                .offset(
                    x: arrowCenterX - QuickPanelController.arrowWidth / 2,
                    y: arrowOnTop ? 0 : bodySize.height
                )
        }
        .frame(
            width: bodySize.width,
            height: bodySize.height + QuickPanelController.arrowHeight,
            alignment: .topLeading
        )
    }
}

/// Triangle arrow shape for the chat bubble.
struct QuickPanelArrow: Shape {
    let pointingUp: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointingUp {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}
