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

    @Test func popupSizeIsCompact() {
        #expect(DictionaryPopupController.popupSize.width == 440)
        #expect(DictionaryPopupController.popupSize.height == 600)
        #expect(DictionaryPopupController.minimumSize.width < DictionaryPopupController.popupSize.width)
    }
}
