import AppKit
import Foundation
import Testing
@testable import TransPeek

/// Dictionary module logic: open modes, lookup requests, five defaults.
@Suite
struct DictionaryModuleTests {
    @Test func popupBrowserIsDefaultMode() {
        #expect(DictionaryOpenMode.allCases.first == .popupBrowser)
        #expect(DictionaryOpenMode(rawValue: "popupBrowser") == .popupBrowser)
        #expect(DictionaryOpenMode(rawValue: "inApp") == .inApp)
        #expect(DictionaryOpenMode(rawValue: "inBrowser") == .inBrowser)
    }

    // Panel selector and Settings share labels/order (Manh 2026-12-23).
    @Test func openModeLabelsAndSymbols() {
        #expect(DictionaryOpenMode.allCases.map(\.displayName)
            == ["In popup browser", "In app", "In browser"])
        let symbols = DictionaryOpenMode.allCases.map(\.symbolName)
        #expect(Set(symbols).count == 3)
        #expect(symbols.allSatisfy { !$0.isEmpty })
    }

    @Test func fiveDefaultPagesBuildURLs() {
        #expect(DictionaryLink.defaults.count == 5)
        for link in DictionaryLink.defaults {
            let request = DictionaryLookupRequest.make(link: link, lookupText: "hello world")
            #expect(request != nil)
            #expect(request?.url.scheme == "https")
            #expect(request?.linkName == link.name)
        }
    }

    // Custom/user links build requests the same way as defaults, so the
    // bar's single open-mode switch covers them too (Manh 2026-12-21).
    @Test func customLinkBuildsRequest() {
        let link = DictionaryLink(name: "Custom", urlTemplate: "https://example.com/lookup/{word}")
        let request = DictionaryLookupRequest.make(link: link, lookupText: "hello")
        #expect(request?.url.absoluteString == "https://example.com/lookup/hello")
        #expect(request?.linkName == "Custom")
    }

    @Test func requestRejectsEmptyText() {
        let link = DictionaryLink.defaults[0]
        #expect(DictionaryLookupRequest.make(link: link, lookupText: "   ") == nil)
    }

    // First open matches the All-in-One extension's 500×610 exactly
    // (Manh 2026-12-21); minimum stays 360×420.
    @Test func popupDefaultSizeMatchesAllInOneExtension() {
        #expect(DictionaryPopupController.defaultPopupSize.width == 500)
        #expect(DictionaryPopupController.defaultPopupSize.height == 610)
        #expect(DictionaryPopupController.minimumSize.width == 360)
        #expect(DictionaryPopupController.minimumSize.height == 420)
    }

    // Remembered sizes clamp to the minimum and to the screen.
    @Test func popupSizeClampsToMinimumAndScreen() {
        let screen = NSSize(width: 1440, height: 900)
        let small = DictionaryPopupController.clampedSize(
            NSSize(width: 100, height: 100), screenSize: screen
        )
        #expect(small.width == 360)
        #expect(small.height == 420)
        let large = DictionaryPopupController.clampedSize(
            NSSize(width: 3000, height: 3000), screenSize: screen
        )
        #expect(large.width == 1440)
        #expect(large.height == 900)
        let kept = DictionaryPopupController.clampedSize(
            NSSize(width: 500, height: 610), screenSize: screen
        )
        #expect(kept.width == 500)
        #expect(kept.height == 610)
    }
}
