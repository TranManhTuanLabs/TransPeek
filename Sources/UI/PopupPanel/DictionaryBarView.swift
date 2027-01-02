import AppKit
import Defaults
import SwiftUI

/// Bottom row of dictionary links in the float panel (SPEC §3.2).
///
/// One button per link from `DictionaryLink.load()`. Every link — defaults
/// and custom alike — opens through the same remembered open mode
/// (popup browser default / in app / external browser, §4.9); no link
/// hardcodes its own presentation. The lookup text is the text the user selected
/// inside the panel when there is one, otherwise the source text that opened
/// the panel — see `PopupView.lookupText`. Favicons load asynchronously via
/// `FaviconService`; until one arrives the button shows the link's SF Symbol,
/// or the first letter of its name in a rounded tile.
///
/// Renders nothing for empty lookup text. The parent (`PopupView`) places this
/// at the bottom of the panel; links are reloaded whenever the panel opens so
/// Settings changes apply without relaunching.
struct DictionaryBarView: View {
    // Thin scrollbar on/off, toggled in the open-mode menu and
    // remembered (Manh 2027-01-01).
    @AppStorage("transpeek_dictionaryShowsScrollbar")
    private var showsThinScrollbar = true
    let lookupText: String
    /// In-app mode hand-off: panel presents the dictionary surface.
    var onOpenInApp: ((DictionaryLookupRequest) -> Void)? = nil
    /// Link currently open in-app, highlighted in the bottom bar.
    var activeLinkName: String? = nil
    /// Bottom bar inside an open lookup: links switch source in place.
    var forceInApp: Bool = false
    /// Quick panel translate closure (first enabled source, doc §5.2).
    var quickTranslate: (@MainActor (String) async throws -> String)? = nil
    /// Tracks the selector popover window so panel dismiss treats clicks
    /// in it as inside, even when the panel is not pinned (#557 feedback).
    var popoverTracker: LanguagePopoverTracker? = nil
    @Environment(\.popupPanel) private var panel

    @Default(.dictionaryDisplayMode) private var displayMode
    @Default(.dictionaryOpenMode) private var openMode
    @Default(.popupFontSize) private var fontSize
    @State private var links: [DictionaryLink] = DictionaryLink.load()
    // Open-mode menu state: hover dwell opens it like Windows.
    @State private var showOpenModeMenu = false
    @AppStorage("transpeek_outsideClickHideBoth") private var outsideClickHideBoth = false
    @State private var openModeHoverTask: Task<Void, Never>?
    // Custom thin scrollbar geometry (half native thickness).
    @State private var scrollOffset: CGFloat = 0
    @State private var contentWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0

    var body: some View {
        if lookupText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            EmptyView()
        } else {
            VStack(spacing: 3) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(links) { link in
                            dictionaryButton(for: link)
                        }
                        if !forceInApp { openModeSelector }
                    }
                    .padding(.horizontal, 4)
                }
                .onScrollGeometryChange(for: [CGFloat].self) { geometry in
                    [geometry.contentOffset.x, geometry.contentSize.width,
                     geometry.containerSize.width]
                } action: { _, values in
                    scrollOffset = values[0]
                    contentWidth = values[1]
                    containerWidth = values[2]
                }
                // Always-visible 3pt thumb: half native thickness,
                // no hover expansion (#567 feedback).
                if showsThinScrollbar, contentWidth > containerWidth, containerWidth > 0 {
                    GeometryReader { proxy in
                        let thumbWidth = max(
                            24, proxy.size.width * containerWidth / contentWidth
                        )
                        let maxOffset = contentWidth - containerWidth
                        let progress = maxOffset > 0
                            ? min(max(scrollOffset / maxOffset, 0), 1) : 0
                        Capsule()
                            .fill(Color.secondary.opacity(0.45))
                            .frame(width: thumbWidth, height: 3)
                            .offset(x: (proxy.size.width - thumbWidth) * progress)
                    }
                    .frame(height: 3)
                    .padding(.horizontal, 4)
                }
            }
            // Marks the bar's region for TrackpadSwipeMonitor (Manh
            // 2026-11-20, 10:13): the bar is a hard no-tab-switch zone —
            // a swipe beginning over it never switches tabs. The marker
            // is a background (behind the ScrollView), so it never
            // becomes a hit view and cannot affect clicks or dragging.
            .background { DictionaryBarMarker() }
            .onAppear { links = DictionaryLink.load() }
        }
    }

    // Open-mode selector at the end of the favicon row (Manh 2026-12-23,
    // via Windows): inside the same horizontal scroll, always next to
    // the last favicon. Hover dwell 300 ms opens it, click is immediate,
    // leaving cancels the pending open (Windows parity, #541 feedback).
    // Shortcut to the Settings picker: same shared key, so changing
    // here syncs Settings and vice versa.
    private var openModeSelector: some View {
        Button {
            openModeHoverTask?.cancel()
            showOpenModeMenu.toggle()
        } label: {
            HStack(spacing: 2) {
                Image(systemName: openMode.symbolName)
                    .font(.system(size: 14))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .frame(height: 16)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help("Open links: \(openMode.displayName)")
        .accessibilityLabel("Open links: \(openMode.displayName)")
        .onHover { hovering in
            openModeHoverTask?.cancel()
            guard hovering, !showOpenModeMenu else { return }
            // Dwell before opening so passing over does not pop it.
            openModeHoverTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                showOpenModeMenu = true
            }
        }
        .popover(isPresented: $showOpenModeMenu, arrowEdge: .bottom) {
            openModeMenu
        }
        .background { InteractiveMarker() }
        .panelHoverHighlight()
    }

    // Mode list with a reserved checkmark column: the remembered mode
    // is checked and semibold, so the selection reads at a glance.
    private var openModeMenu: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(DictionaryOpenMode.allCases, id: \.self) { mode in
                Button {
                    openMode = mode
                    showOpenModeMenu = false
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(mode == openMode ? 1 : 0)
                            .frame(width: 14)
                        Text(mode.displayName)
                            .fontWeight(mode == openMode ? .semibold : .regular)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == openMode ? .isSelected : [])
            }
            Divider().padding(.vertical, 2)
            Text("Outside click").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
            Button { outsideClickHideBoth = false; showOpenModeMenu = false } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark").opacity(outsideClickHideBoth ? 0 : 1).frame(width: 14)
                    Text("Hide popup first"); Spacer(minLength: 0)
                }.padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { outsideClickHideBoth = true; showOpenModeMenu = false } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark").opacity(outsideClickHideBoth ? 1 : 0).frame(width: 14)
                    Text("Hide popup and panel"); Spacer(minLength: 0)
                }.padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain)
            Divider().padding(.vertical, 2)
            Button {
                showsThinScrollbar.toggle()
                showOpenModeMenu = false
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .opacity(showsThinScrollbar ? 1 : 0)
                        .frame(width: 14)
                    Text(showsThinScrollbar ? "Hide scrollbar" : "Show scrollbar")
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(6)
        .frame(minWidth: 180)
        // Register this popover window with the dismiss monitor.
        .background {
            if let popoverTracker {
                WindowCaptureView(tracker: popoverTracker)
            }
        }
    }

    private func dictionaryButton(for link: DictionaryLink) -> some View {
        Button {
            open(link)
        } label: {
            HStack(spacing: 4) {
                DictionaryLinkIconView(link: link)
                if displayMode == .iconText {
                    Text(link.name)
                        .font(.system(size: CGFloat(fontSize)))
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(link.name == activeLinkName ? Color.accentColor : .secondary)
        .help(link.name)
        .accessibilityAddTraits(link.name == activeLinkName ? .isSelected : [])
        .onHover { hovering in
            // Dictionary entries open a website, so they are links:
            // system pointing-hand cursor on hover (Manh 2026-11-20),
            // same as the GitHub links in the bottom bar.
            if hovering { NSCursor.pointingHand.set() } else { NSCursor.arrow.set() }
        }
        .background { InteractiveMarker() }
        // Hover highlight (Manh 2026-11-21): the whole button — icon +
        // text — lights up, like every other panel button. (Manh let
        // me choose text-only vs icon+text; the whole button is the
        // consistent choice — the tint wraps the button, and a text-only
        // tint would look off next to the icon.)
        .panelHoverHighlight()
    }

    // Opens per the remembered mode: popup browser (default), in app,
    // or external browser. Module owns popup/in-app presentation.
    private func open(_ link: DictionaryLink) {
        guard let request = DictionaryLookupRequest.make(link: link, lookupText: lookupText)
        else { return }
        // Inside an open lookup every link switches source in place,
        // keeping the same text/session (SeeLess Android parity).
        if forceInApp {
            onOpenInApp?(request)
            return
        }
        switch openMode {
        case .popupBrowser:
            DictionaryPopupController.shared.show(request: request, anchor: panel, quickTranslate: quickTranslate)
        case .inApp:
            onOpenInApp?(request)
        case .inBrowser:
            NSWorkspace.shared.open(request.url)
        }
    }

}

/// Shared dictionary-link icon for the panel bar and Settings Dictionary tab.
/// Loads through the same `FaviconService` cache; fallback order matches the
/// panel: favicon, SF Symbol, then first-letter tile.
struct DictionaryLinkIconView: View {
    let link: DictionaryLink
    @StateObject private var faviconService = FaviconService.shared

    var body: some View {
        Group {
            if let favicon = faviconService.cachedImage(for: link) {
                Image(nsImage: favicon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            } else if let symbolName = link.iconSystemName, !symbolName.isEmpty {
                Image(systemName: symbolName)
                    .font(.system(size: 14))
                    .frame(width: 16, height: 16)
            } else {
                // First-letter tile when no favicon is available.
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.15))
                    Text(String(link.name.prefix(1)).uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 16, height: 16)
            }
        }
        .task(id: link) {
            _ = await faviconService.image(for: link)
        }
        .accessibilityHidden(true)
    }
}

/// NSView marker placed as `.background()` on the dictionary link bar's
/// ScrollView. `TrackpadSwipeMonitor` treats the bar as a hard
/// no-tab-switch zone (Manh 2026-11-20, 10:13): it finds this marker by
/// rect containment (same pattern as `InteractiveMarkerView` in
/// `PopupPanel.shouldStartWindowDrag`). A plain NSView — it draws
/// nothing and, as a background behind the ScrollView, never becomes a
/// hit view, so it cannot affect clicks or window dragging.
final class DictionaryBarMarkerView: NSView {}

struct DictionaryBarMarker: NSViewRepresentable {
    func makeNSView(context: Context) -> DictionaryBarMarkerView { DictionaryBarMarkerView() }
    func updateNSView(_: DictionaryBarMarkerView, context: Context) {}
}
