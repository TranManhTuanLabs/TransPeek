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
    let request: DictionaryLookupRequest
    @Published private(set) var state: DictionaryLoadState = .idle
    @Published private(set) var progress: Double = 0
    private(set) var webView: WKWebView?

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
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.allowsBackForwardNavigationGestures = true
        webView = view
        load(request.url)
    }

    // Reloads the lookup page after an error.
    func retry() {
        guard let webView else { start(); return }
        load(request.url, in: webView)
    }

    // Ends the session: stop loading, detach, drop the web view.
    func end() {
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
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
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
