import Foundation
import XCTest

@testable import TransPeek

/// Tests for the ViewModel wiring (step 2d): the player owns the
/// cursor, and the view model mirrors it into the exact word
/// (`currentTokenIdx`) plus the slide/line derived from it through
/// the map. Manual seeks go through the player, so the cursor and
/// the derived slide/line can never disagree — and a later play()
/// resumes from the stepped-to word, not from a stale slide start.
/// No coordinator is needed here: `ttsEnabled` is off, so playback
/// would use the silent WPM driver.
@MainActor
final class RSVPViewModelTests: XCTestCase {
    /// 9 words, 3 lines (newline breaks), chunkSize 2.
    /// Slides start at [0, 2, 4, 6, 8]; lines start at [0, 3, 6].
    private let text = "Alpha beta gamma.\nDelta epsilon zeta.\nEta theta iota."

    private func makeViewModel(style: ReadingStyle = .style1) -> RSVPViewModel {
        RSVPViewModel(
            text: text,
            wpm: 500,
            chunkSize: 2,
            readingStyle: style,
            ttsEnabled: false
        )
    }

    func testStepForwardMovesTokenToNextSlideStart() {
        let vm = makeViewModel()
        XCTAssertEqual(vm.currentTokenIdx, 0)
        XCTAssertEqual(vm.currentSlideIndex, 0)
        vm.stepForward()
        // Next slide starts at word 2 ("gamma.").
        XCTAssertEqual(vm.currentTokenIdx, 2)
        XCTAssertEqual(vm.currentSlideIndex, 1)
        vm.stepForward()
        XCTAssertEqual(vm.currentTokenIdx, 4)
        XCTAssertEqual(vm.currentSlideIndex, 2)
    }

    func testStepBackMovesTokenToPrevSlideStart() {
        let vm = makeViewModel()
        vm.stepForward()
        vm.stepForward()
        XCTAssertEqual(vm.currentTokenIdx, 4)
        vm.stepBack()
        XCTAssertEqual(vm.currentTokenIdx, 2)
        XCTAssertEqual(vm.currentSlideIndex, 1)
        vm.stepBack()
        XCTAssertEqual(vm.currentTokenIdx, 0)
        XCTAssertEqual(vm.currentSlideIndex, 0)
    }

    func testSeekMovesTokenToSlideStart() {
        let vm = makeViewModel()
        // Halfway through 5 slides -> slide 2, starting at word 4.
        vm.seek(to: 0.5)
        XCTAssertEqual(vm.currentSlideIndex, 2)
        XCTAssertEqual(vm.currentTokenIdx, 4)
    }

    func testRestartMovesTokenToZero() {
        let vm = makeViewModel()
        vm.stepForward()
        vm.stepForward()
        XCTAssertEqual(vm.currentTokenIdx, 4)
        vm.restart()
        XCTAssertEqual(vm.currentTokenIdx, 0)
        XCTAssertEqual(vm.currentSlideIndex, 0)
    }

    func testStepForwardStyle2MovesTokenToNextLineStart() {
        let vm = makeViewModel(style: .style2)
        XCTAssertEqual(vm.style2CurrentLineIndex, 0)
        vm.stepForward()
        // Next line starts at word 3 ("Delta").
        XCTAssertEqual(vm.currentTokenIdx, 3)
        XCTAssertEqual(vm.style2CurrentLineIndex, 1)
        vm.stepForward()
        XCTAssertEqual(vm.currentTokenIdx, 6)
        XCTAssertEqual(vm.style2CurrentLineIndex, 2)
    }

    func testCurrentPivotOffsetFollowsCurrentWord() {
        let vm = makeViewModel()
        // Slide 0 is "Alpha beta": the current word is "Alpha"
        // (word 0), pivot = its middle char ("Alpha".count / 2 = 2).
        XCTAssertEqual(vm.currentPivotOffset, 2)
        vm.stepForward()
        // Slide 1 is "gamma. Delta": the current word is "gamma."
        // (word 2), pivot = "gamma.".count / 2 = 3, at offset 0.
        XCTAssertEqual(vm.currentPivotOffset, 3)
    }
}
