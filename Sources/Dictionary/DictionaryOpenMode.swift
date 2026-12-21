import Defaults
import Foundation

// Dictionary module (Manh 2026-12-21): separate module, light panel
// connection. The panel passes a word + chosen link in; the module owns
// presentation, web view, navigation and session lifetime.

/// How a dictionary link opens. Popup browser is the default (Manh
/// 2026-12-21): a small floating frame near the panel, like the
/// Cambridge dictionary extension popup.
enum DictionaryOpenMode: String, CaseIterable, Defaults.Serializable {
    case popupBrowser // Small floating popup browser (default)
    case inApp        // WKWebView replacing panel center content
    case inBrowser    // External default browser (old behaviour)
}

extension Defaults.Keys {
    /// Open mode for dictionary links, remembered across launches.
    static let dictionaryOpenMode = Key<DictionaryOpenMode>(
        "transpeek_dictionaryOpenMode", default: .popupBrowser
    )

    /// Popup size the user last dragged to, remembered across sessions;
    /// defaults are the All-in-One extension's 500×610 (Manh 2026-12-21).
    static let dictionaryPopupWidth = Key<Double>(
        "transpeek_dictionaryPopupWidth", default: 500
    )
    static let dictionaryPopupHeight = Key<Double>(
        "transpeek_dictionaryPopupHeight", default: 610
    )
}

/// One lookup request handed from the panel to the dictionary module.
struct DictionaryLookupRequest: Equatable {
    let word: String
    let linkName: String
    let url: URL

    // Builds a request from a link + lookup text; nil when unusable.
    static func make(link: DictionaryLink, lookupText: String) -> DictionaryLookupRequest? {
        guard let url = link.url(for: lookupText) else { return nil }
        let word = lookupText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return nil }
        return DictionaryLookupRequest(word: word, linkName: link.name, url: url)
    }
}
