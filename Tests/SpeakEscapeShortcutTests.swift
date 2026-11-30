import XCTest
@testable import TransPeek

/// Tests for `SpeakEscapeShortcut.shouldStop` (Manh 2026-11-30):
/// Esc stops the on-page session only while it is live and the
/// app being read is frontmost — never in TransPeek's own windows
/// (their Esc belongs to them) and never in another app.
final class SpeakEscapeShortcutTests: XCTestCase {
    private let appID = "com.tranmanhtuanlabs.transpeek"
    private let chromeID = "com.google.Chrome"
    private let wordID = "com.microsoft.Word"

    func testStopsWhenLiveAndSpeakingAppFrontmost() {
        XCTAssertTrue(SpeakEscapeShortcut.shouldStop(
            isActive: true, speakingAppBundleID: chromeID,
            frontmostAppBundleID: chromeID, appBundleID: appID))
    }

    func testDoesNotStopWhenSessionIdle() {
        XCTAssertFalse(SpeakEscapeShortcut.shouldStop(
            isActive: false, speakingAppBundleID: chromeID,
            frontmostAppBundleID: chromeID, appBundleID: appID))
    }

    func testDoesNotStopWhenAnotherAppFrontmost() {
        XCTAssertFalse(SpeakEscapeShortcut.shouldStop(
            isActive: true, speakingAppBundleID: chromeID,
            frontmostAppBundleID: wordID, appBundleID: appID))
    }

    func testDoesNotStopWhenSpeakingAppIsTransPeek() {
        // A session started from TransPeek itself (e.g. the
        // alternative icon in the Read window): Esc there belongs
        // to the Read window (close), not to the indicator.
        XCTAssertFalse(SpeakEscapeShortcut.shouldStop(
            isActive: true, speakingAppBundleID: appID,
            frontmostAppBundleID: appID, appBundleID: appID))
    }

    func testDoesNotStopWhenSpeakingAppUnknown() {
        XCTAssertFalse(SpeakEscapeShortcut.shouldStop(
            isActive: true, speakingAppBundleID: nil,
            frontmostAppBundleID: chromeID, appBundleID: appID))
        XCTAssertFalse(SpeakEscapeShortcut.shouldStop(
            isActive: true, speakingAppBundleID: "",
            frontmostAppBundleID: chromeID, appBundleID: appID))
    }

    func testDoesNotStopWhenNoFrontmostApp() {
        XCTAssertFalse(SpeakEscapeShortcut.shouldStop(
            isActive: true, speakingAppBundleID: chromeID,
            frontmostAppBundleID: nil, appBundleID: appID))
    }
}
