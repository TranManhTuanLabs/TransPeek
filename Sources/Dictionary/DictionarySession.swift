import Foundation
import WebKit

/// Loading state of one dictionary lookup session.
enum DictionaryLoadState: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

/// Owns the WKWebView and navigation for one lookup session.
/// Session dies on any exit, but website data persists in a dedicated
/// dictionary store so sign-in/captcha cookies survive (Manh 2026-12-31).
@MainActor
final class DictionarySession: NSObject, ObservableObject {
    // Current lookup; switching link keeps the same session/web view.
    @Published private(set) var request: DictionaryLookupRequest
    @Published private(set) var state: DictionaryLoadState = .idle
    @Published private(set) var progress: Double = 0
    @Published private(set) var canGoBack = false
    private(set) var webView: WKWebView?
    /// Quick panel hook (doc §5): selected text + rect in web-view
    /// coordinates, empty text on deselect. Light connection only.
    var onSelectionChange: ((String, CGRect, WKWebView) -> Void)?
    // Dedicated persistent store: cookies/sign-in survive sessions,
    // isolated from Safari and clearable from the header button.
    private static let dataStore = WKWebsiteDataStore(
        forIdentifier: UUID(uuidString: "7C3A9E42-5B1D-4F80-9A6E-2D4C8B1F0A35")!
    )

    init(request: DictionaryLookupRequest) {
        self.request = request
        super.init()
    }

    // Lazily creates the web view and starts loading the lookup page.
    func start() {
        guard webView == nil else { return }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = Self.dataStore
        // Selection reporting for the Quick panel (doc §5).
        configuration.userContentController.add(self, name: "transpeekSelection")
        configuration.userContentController.addUserScript(WKUserScript(
            source: Self.selectionScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true
        ))
        let view = WKWebView(frame: .zero, configuration: configuration)
        // Mobile Safari identity by default: responsive narrow pages.
        applyUserAgent(to: view)
        view.navigationDelegate = self
        view.allowsBackForwardNavigationGestures = true
        webView = view
        load(request.url)
    }

    // Switches dictionary source in place (SeeLess Android parity):
    // cancel the old load, keep the looked-up text, reuse one web view.
    // The session only dies on X/close/tab change/panel hide (end()).
    func switchTo(_ newRequest: DictionaryLookupRequest) {
        guard newRequest.url != request.url else { return }
        QuickPanelController.shared.hide()
        request = newRequest
        guard let webView else { start(); return }
        // Stop page audio/video before switching source.
        webView.pauseAllMediaPlayback(completionHandler: nil)
        webView.stopLoading()
        load(newRequest.url, in: webView)
    }

    // Back walks web history; X ends the session (Windows parity).
    func goBack() {
        guard let webView, webView.canGoBack else { return }
        QuickPanelController.shared.hide()
        webView.goBack()
    }

    // Mobile/desktop identity switch from the header settings menu.
    static let mobileUserAgentKey = "transpeek_dictionaryMobileUserAgent"
    func setMobileUserAgent(_ mobile: Bool) {
        UserDefaults.standard.set(mobile, forKey: Self.mobileUserAgentKey)
        guard let webView else { return }
        applyUserAgent(to: webView)
        retry()
    }

    // Applies the remembered mobile/desktop identity to the web view.
    private func applyUserAgent(to view: WKWebView) {
        let mobile = UserDefaults.standard.object(
            forKey: Self.mobileUserAgentKey
        ) as? Bool ?? true
        view.customUserAgent = mobile
            ? "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
            : nil
    }

    // Clears cookies, sign-in, cache and site storage, then reloads.
    func clearWebsiteData() {
        webView?.pauseAllMediaPlayback(completionHandler: nil)
        webView?.stopLoading()
        Self.dataStore.removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast
        ) { [weak self] in
            Task { @MainActor in self?.retry() }
        }
    }

    // Reloads the lookup page after an error.
    func retry() {
        guard let webView else { start(); return }
        load(request.url, in: webView)
    }

    // Ends the session: stop loading, detach, drop the web view.
    func end() {
        QuickPanelController.shared.hide()
        // Pause media first (YouGlish audio), then blank the page so
        // nothing keeps playing after X/Esc/panel hide.
        webView?.pauseAllMediaPlayback(completionHandler: nil)
        webView?.configuration.userContentController
            .removeScriptMessageHandler(forName: "transpeekSelection")
        webView?.stopLoading()
        if let blank = URL(string: "about:blank") {
            webView?.load(URLRequest(url: blank))
        }
        webView?.navigationDelegate = nil
        webView = nil
        state = .idle
        progress = 0
        canGoBack = false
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
        canGoBack = webView.canGoBack
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        progress = max(progress, webView.estimatedProgress)
        canGoBack = webView.canGoBack
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        progress = 1
        state = .loaded
        canGoBack = webView.canGoBack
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
        // Cloudflare Turnstile needs about:blank/srcdoc subframes.
        let isChallengeSubframe = scheme == "about"
            && navigationAction.targetFrame?.isMainFrame == false
        decisionHandler(
            scheme == "http" || scheme == "https" || isChallengeSubframe
                ? .allow : .cancel
        )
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
