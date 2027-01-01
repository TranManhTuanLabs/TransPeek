import AppKit
import WebKit

/// Light connection from a dictionary WKWebView selection to the Quick
/// panel (doc §5.1): converts the page rect to screen coordinates and
/// hands text + rect + translate closure to the module. The dictionary
/// side knows nothing about presentation; the Quick panel knows nothing
/// about the dictionary.
@MainActor
enum QuickPanelSelection {
    // Shows/hides the Quick panel for one selection-change event.
    static func handle(
        text: String,
        pageRect: CGRect,
        webView: WKWebView,
        translate: @escaping @MainActor (String) async throws -> String
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let window = webView.window else {
            QuickPanelController.shared.hide() // deselect dismisses
            return
        }
        // Page coords are top-left origin; AppKit view coords bottom-left.
        let viewRect = CGRect(
            x: pageRect.minX,
            y: webView.bounds.height - pageRect.maxY,
            width: pageRect.width, height: pageRect.height
        )
        let windowRect = webView.convert(viewRect, to: nil)
        let screenRect = window.convertToScreen(windowRect)
        QuickPanelController.shared.show(
            text: trimmed, selectionScreenRect: screenRect, translate: translate
        )
    }
}
