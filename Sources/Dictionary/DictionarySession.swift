import Foundation
import WebKit

/// Loading state of one dictionary lookup session.
enum DictionaryLoadState: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

/// Owns the WKWebView and navigation for one temporary lookup session.
/// Session dies on any exit: `end()` stops loading and drops the view,
/// and the non-persistent data store keeps nothing on disk.
@MainActor
final class DictionarySession: NSObject, ObservableObject {
    // Current lookup; switching link keeps the same session/web view.
    @Published private(set) var request: DictionaryLookupRequest
    @Published private(set) var state: DictionaryLoadState = .idle
    @Published private(set) var progress: Double = 0
    private(set) var webView: WKWebView?
    /// Quick panel hook (doc §5): selected text + rect in web-view
    /// coordinates, empty text on deselect. Light connection only.
    var onSelectionChange: ((String, CGRect, WKWebView) -> Void)?

    init(request: DictionaryLookupRequest) {
        self.request = request
        super.init()
    }

    // Lazily creates the web view and starts loading the lookup page.
    func start() {
        guard webView == nil else { return }
        let configuration = WKWebViewConfiguration()
        // Temporary session: cookies/cache live in memory only.
        configuration.websiteDataStore = .nonPersistent()
        // Selection reporting for the Quick panel (doc §5).
        configuration.userContentController.add(self, name: "transpeekSelection")
        configuration.userContentController.addUserScript(WKUserScript(
            source: Self.selectionScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true
        ))
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.allowsBackForwardNavigationGestures = true
        webView = view
        load(request.url)
    }

    // Switches dictionary source in place (SeeLess Android parity):
    // cancel the old load, keep the looked-up text, reuse one web view.
    // The session only dies on Back/close/tab change/panel hide (end()).
    func switchTo(_ newRequest: DictionaryLookupRequest) {
        guard newRequest.url != request.url else { return }
        QuickPanelController.shared.hide()
        request = newRequest
        guard let webView else { start(); return }
        webView.stopLoading()
        load(newRequest.url, in: webView)
    }

    // Reloads the lookup page after an error.
    func retry() {
        guard let webView else { start(); return }
        load(request.url, in: webView)
    }

    // Ends the session: stop loading, detach, drop the web view.
    func end() {
        QuickPanelController.shared.hide()
        webView?.configuration.userContentController
            .removeScriptMessageHandler(forName: "transpeekSelection")
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView = nil
        state = .idle
        progress = 0
    }

    private func load(_ url: URL) {
        guard let webView else { return }
        load(url, in: webView)
    }

    private func load(_ url: URL, in view: WKWebView) {
        state = .loading
        progress = 0
        view.load(URLRequest(url: url))
    }
}

// Navigation callbacks drive loading/error state for the header UI.
extension DictionarySession: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        state = .loading
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        progress = max(progress, webView.estimatedProgress)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        progress = 1
        state = .loaded
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        report(error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: any Error
    ) {
        report(error)
    }

    // Only web pages stay in-app; other schemes are cancelled quietly.
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let scheme = navigationAction.request.url?.scheme?.lowercased()
        decisionHandler(scheme == "http" || scheme == "https" ? .allow : .cancel)
    }

    private func report(_ error: any Error) {
        // A cancelled load (session ending, scheme blocked) is not an error UI.
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorCancelled { return }
        state = .failed(error.localizedDescription)
    }
}

// Selection messages from the page drive the Quick panel (doc §5).
extension DictionarySession: WKScriptMessageHandler {
    // Reports selection text + bounding rect on every selection change.
    static let selectionScript = """
    document.addEventListener('selectionchange', () => {
      const sel = window.getSelection();
      const text = sel ? sel.toString() : '';
      let rect = {x:0, y:0, width:0, height:0};
      if (sel && sel.rangeCount > 0 && text.trim()) {
        const r = sel.getRangeAt(0).getBoundingClientRect();
        rect = {x:r.x, y:r.y, width:r.width, height:r.height};
      }
      window.webkit.messageHandlers.transpeekSelection
        .postMessage({text: text, rect: rect});
    });
    """

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let webView,
              let body = message.body as? [String: Any],
              let text = body["text"] as? String,
              let rect = body["rect"] as? [String: Any]
        else { return }
        let frame = CGRect(
            x: rect["x"] as? Double ?? 0, y: rect["y"] as? Double ?? 0,
            width: rect["width"] as? Double ?? 0,
            height: rect["height"] as? Double ?? 0
        )
        onSelectionChange?(text, frame, webView)
    }
}
