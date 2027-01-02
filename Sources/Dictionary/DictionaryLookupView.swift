import SwiftUI
import WebKit

/// SwiftUI wrapper for the session's WKWebView (macOS 15 has no native
/// SwiftUI WebView; that needs macOS 26).
struct DictionaryWebView: NSViewRepresentable {
    let session: DictionarySession

    func makeNSView(context: Context) -> WKWebView {
        session.start()
        // start() always creates the view; fallback keeps the type happy.
        return session.webView ?? WKWebView()
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    // Session teardown when the surface leaves the hierarchy.
    static func dismantleNSView(_ nsView: WKWebView, coordinator: ()) {
        nsView.stopLoading()
    }
}

/// Dictionary surface shared by popup and in-panel presentations:
/// app-drawn Back top-left, title, optional close, progress, error retry.
struct DictionaryLookupView: View {
    @ObservedObject var session: DictionarySession
    let showsClose: Bool
    let onClose: () -> Void
    // Optional shortcut left of Back (in-app pin; nil in popup browser).
    var leadingAccessory: AnyView? = nil
    // Popup browser only: reset frame to default size.
    var onResetFrame: (() -> Void)? = nil
    @State private var showClearDataConfirm = false
    @AppStorage(DictionarySession.mobileUserAgentKey) private var mobileUserAgent = true
    @AppStorage("transpeek_dictionaryPopupAlwaysKeepOpen") private var alwaysKeepOpen = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if case .loading = session.state {
                ProgressView(value: max(session.progress, 0.05))
                    .progressViewStyle(.linear)
                    .controlSize(.small)
            }
            if case .failed(let message) = session.state {
                errorView(message)
            } else {
                DictionaryWebView(session: session)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Content zone: horizontal swipe belongs to page;
                    // title/header rows above still switch tabs.
                    .background { DictionaryBarMarker() }
            }
        }
        // Fill the whole panel area below the title (no intrinsic height).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
    }

    // Back walks web history; X closes back to the translation.
    private var header: some View {
        HStack(spacing: 8) {
            // Pin shortcut sits left of Back while reading in-app.
            if let leadingAccessory {
                leadingAccessory
            }
            Button(action: session.goBack) {
                Label("Back", systemImage: "chevron.left")
            }
            // Bordered like Windows: clear hit target.
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!session.canGoBack)
            .help("Back")
            Text(session.request.linkName)
                .font(.headline)
                .lineLimit(1)
            Text(session.request.word)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            // Decor pin styles left of settings (popup only).
            if onResetFrame != nil {
                PinDecorRow(pinned: false)
            }
            // WebView settings: mobile/desktop identity + clear data.
            Menu {
                Button {
                    mobileUserAgent = true
                    session.setMobileUserAgent(true)
                } label: {
                    Text(mobileUserAgent ? "✓ Mobile site (Default)" : "  Mobile site (Default)")
                }
                Button {
                    mobileUserAgent = false
                    session.setMobileUserAgent(false)
                } label: {
                    Text(mobileUserAgent ? "  Desktop site" : "✓ Desktop site")
                }
                if onResetFrame != nil {
                    Divider()
                    Button { alwaysKeepOpen = false } label: {
                        Text(alwaysKeepOpen ? "  Pin to keep open" : "✓ Pin to keep open")
                    }
                    Button { alwaysKeepOpen = true } label: {
                        Text(alwaysKeepOpen ? "✓ Pin: Always keep open" : "  Pin: Always keep open")
                    }
                }
                if let onResetFrame {
                    Divider()
                    Button("Reset window size", action: onResetFrame)
                }
                Divider()
                Button(role: .destructive) {
                    showClearDataConfirm = true
                } label: {
                    Label("Clear cookies and site data", systemImage: "trash")
                }
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Dictionary web settings")
            .confirmationDialog(
                "Clear dictionary cookies, sign-in and cache?",
                isPresented: $showClearDataConfirm,
                titleVisibility: .visible
            ) {
                Button("Clear", role: .destructive) {
                    session.clearWebsiteData()
                }
                Button("Cancel", role: .cancel) {}
            }
            if showsClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                }
                // Bordered like Windows: clear hit target.
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Close")
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // Clean error state with retry; never raw web error pages.
    private func errorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Could not load the dictionary page.")
                .font(.headline)
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try Again") { session.retry() }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
