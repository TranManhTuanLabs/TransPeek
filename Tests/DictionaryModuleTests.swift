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
