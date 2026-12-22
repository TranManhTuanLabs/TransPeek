import AppKit
import Foundation
import Testing
@testable import TransPeek

/// Quick panel logic: ENVI sizing, placement flip/clamp, first source.
@Suite
@MainActor
struct QuickPanelTests {
    // Short text shrink-wraps well under the 200 cap (doc §5.3.1).
    @Test func shortTextShrinkWraps() {
        let size = QuickPanelController.bodySize(for: "Xin chào")
        #expect(size.width < QuickPanelController.maxWidth)
        #expect(size.height == QuickPanelController.lineHeight
            + QuickPanelController.verticalPadding * 2)
    }

    // Long text wraps at the 200 cap and height caps with scroll.
    @Test func longTextCapsWidthAndHeight() {
        let text = String(repeating: "câu dịch rất dài ", count: 80)
        let size = QuickPanelController.bodySize(for: text)
        #expect(size.width <= QuickPanelController.maxWidth)
        #expect(size.height == QuickPanelController.maxBodyHeight)
    }

    // Above selection by default; flips below near the top edge.
    @Test func placementFlipsNearTopEdge() {
        let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let body = NSSize(width: 160, height: 60)
        let low = QuickPanelController.placement(
            bodySize: body,
            selection: NSRect(x: 600, y: 300, width: 120, height: 20),
            screen: screen
        )
        #expect(low.arrowOnTop == false)
        #expect(low.origin.y > 320)
        let high = QuickPanelController.placement(
            bodySize: body,
            selection: NSRect(x: 600, y: 860, width: 120, height: 20),
            screen: screen
        )
        #expect(high.arrowOnTop == true)
        #expect(high.origin.y < 860)
    }

    // Edge clamp shifts panel in; arrow still tracks selection centre.
    @Test func placementClampsAndArrowTracks() {
        let screen = NSRect(x: 0, y: 0, width: 800, height: 600)
        let place = QuickPanelController.placement(
            bodySize: NSSize(width: 200, height: 60),
            selection: NSRect(x: 760, y: 300, width: 30, height: 20),
            screen: screen
        )
        #expect(place.origin.x + 200 <= 800 - 5)
        #expect(place.arrowCenterX > 100) // aimed right, not panel centre
        #expect(place.arrowCenterX <= 200 - 12)
    }

    // Exactly one source: the first enabled in main-panel order.
    @Test func firstEnabledSourceWins() {
        #expect(QuickPanelController.firstSourceID(from: ["google", "bing"]) == "google")
        #expect(QuickPanelController.firstSourceID(from: ["bing", "google"]) == "bing")
        #expect(QuickPanelController.firstSourceID(from: []) == nil)
    }
}
