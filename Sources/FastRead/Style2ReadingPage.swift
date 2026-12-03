import Defaults
import SwiftUI

/// Style 2 ("basic reading") page — a scrollable reading page, not RSVP
/// chunks. The whole text is shown at once and the reader scrolls freely;
/// Play advances a focus line one line at a time (the line is Style 2's
/// focus, the way the centred chunk is Style 1's). The current word is
/// highlighted (with its sentence/cluster, per the Settings highlight
/// layers) only when the "Highlight current text" toggle is on, or
/// automatically while TTS is reading this text, so the spoken text stays
/// visible. Shared by the Window Read and the Fast Read Lite panel — the
/// only difference is the horizontal padding.
struct Style2ReadingPage: View {
    @ObservedObject var viewModel: RSVPViewModel
    /// Horizontal padding (Window 32, Lite 12) — matches each surface's
    /// book page, so the page lines up with the Style 1 text.
    var horizontalPadding: CGFloat = 32

    /// The Settings highlight colors + Show toggles (read live, so a
    /// change in Settings applies at once — the same colors the on-page
    /// highlight uses, so the reader looks exactly like the page).
    /// The block layer is deliberately NOT used here: the block is the
    /// whole text being read, so it would wash out the entire page.
    @Default(.highlightWordHex) private var wordHex: String
    @Default(.highlightWordShown) private var wordShown: Bool
    @Default(.highlightSentenceHex) private var sentenceHex: String
    @Default(.highlightSentenceShown) private var sentenceShown: Bool
    @Default(.highlightClusterHex) private var clusterHex: String
    @Default(.highlightClusterShown) private var clusterShown: Bool

    /// The word highlight is on when the toggle is on, or automatically
    /// while the TTS read-along is speaking (so the spoken text stays
    /// visible without the reader having to turn the toggle on first).
    /// TTS here means the read-along toggle is on AND the read is
    /// playing (Manh 2026-11-21, CI314 fix) — the chunk speech does
    /// not register as "playing this text" on the coordinator, so the
    /// view model owns the state, not the coordinator.
    private var isHighlightVisible: Bool {
        viewModel.highlightCurrentText || (viewModel.ttsEnabled && viewModel.isPlaying)
    }

    /// Reading colors for the chosen scheme (same mapping as the Style 1
    /// book page, so the two styles never disagree on text color).
    private var readingForeground: Color {
        viewModel.colorScheme == .dark ? .white : .black
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(viewModel.style2Lines.enumerated()), id: \.offset) { index, line in
                        lineText(line, at: index)
                            // Body size is the focus-size control scaled
                            // down (0.4×, the same ratio as the Style 1
                            // around text) — the "Focus size" picker is
                            // the font zoom for this page, so the default
                            // 80 reads as a comfortable 32pt body.
                            .font(.system(size: viewModel.fontSize * 0.4))
                            .foregroundStyle(readingForeground)
                            // Selectable (Manh 2026-11-22): the reader
                            // can select a word in Basic Reading to
                            // translate it (the alternative icon appears
                            // on the selection). Selection is a
                            // click-drag, so it never conflicts with the
                            // trackpad swipe (font size) — the page
                            // stays a ScrollView and scrolls the same.
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 16)
            }
            // No user scrolling (Manh 2026-11-22): a vertical swipe is
            // the font-size gesture, not a scroll — it must never scroll
            // the page along with changing the font (they conflict).
            // Programmatic scrolling still works, so Play keeps
            // auto-scrolling the focus line into view (scrollTo below).
            .scrollDisabled(true)
            // Keep the focused line in view as Play advances it.
            .onChange(of: viewModel.style2CurrentLineIndex) { _, newIndex in
                withAnimation(.easeOut(duration: 0.25)) {
                    proxy.scrollTo(newIndex, anchor: .center)
                }
            }
        }
    }

    /// The line as one Text: each word is its own AttributedString piece
    /// (joined with `+=`, so the line still flows as a single paragraph),
    /// and the current word — plus its sentence/cluster, per the Settings
    /// layers — gets a backgroundColor when highlighting is on. Other lines
    /// stay plain. Word wins over sentence, sentence over cluster
    /// (the most specific layer on top, like the on-page draw order).
    /// Space runs between two words of the same sentence/cluster get
    /// that layer's colour too, so the band is one continuous stretch
    /// instead of separate islands behind each word.
    /// AttributedString, not Text + background(): background() returns
    /// `some View` and cannot be joined back into a Text.
    private func lineText(_ line: String, at lineIndex: Int) -> Text {
        guard isHighlightVisible, lineIndex == viewModel.style2CurrentLineIndex else {
            return Text(line)
        }
        let map = viewModel.tokenMap
        guard map.lineStartWordIndices.indices.contains(lineIndex),
              viewModel.currentTokenIdx < map.tokens.count else { return Text(line) }
        let lineStart = map.lineStartWordIndices[lineIndex]
        let current = map.tokens[viewModel.currentTokenIdx]
        let runs = lineRuns(line)
        let wordCount = runs.reduce(0) { $0 + ($1.isWord ? 1 : 0) }
        var wordIndex = 0
        var result = AttributedString()
        for run in runs {
            var piece = AttributedString(run.text)
            if run.isWord {
                let tokenIndex = lineStart + wordIndex
                if map.tokens.indices.contains(tokenIndex) {
                    let token = map.tokens[tokenIndex]
                    if tokenIndex == viewModel.currentTokenIdx, wordShown {
                        piece.backgroundColor = wordColor
                    } else if token.sentenceIndex == current.sentenceIndex, sentenceShown {
                        piece.backgroundColor = sentenceColor
                    } else if token.paragraphIndex == current.paragraphIndex, clusterShown {
                        piece.backgroundColor = clusterColor
                    }
                }
                wordIndex += 1
            } else if wordIndex > 0, wordIndex < wordCount {
                // Space between two words of this line: paint it with the
                // sentence/cluster colour of the words on both sides, so
                // the band is continuous (spaces had no background, which
                // is why the highlight looked fragmented).
                let prevIndex = lineStart + wordIndex - 1
                let nextIndex = lineStart + wordIndex
                if map.tokens.indices.contains(prevIndex),
                   map.tokens.indices.contains(nextIndex) {
                    let prev = map.tokens[prevIndex]
                    let next = map.tokens[nextIndex]
                    if prev.sentenceIndex == next.sentenceIndex,
                       prev.sentenceIndex == current.sentenceIndex, sentenceShown {
                        piece.backgroundColor = sentenceColor
                    } else if prev.paragraphIndex == next.paragraphIndex,
                              prev.paragraphIndex == current.paragraphIndex, clusterShown {
                        piece.backgroundColor = clusterColor
                    }
                }
            }
            result += piece
        }
        return Text(result)
    }

    /// The line split into word runs and space runs, preserving the
    /// exact spacing — so the rendered line looks identical to the
    /// plain Text it replaces.
    private func lineRuns(_ line: String) -> [(text: String, isWord: Bool)] {
        var runs: [(text: String, isWord: Bool)] = []
        var index = line.startIndex
        while index < line.endIndex {
            let start = index
            let isWord = line[index] != " "
            while index < line.endIndex && (line[index] != " ") == isWord {
                index = line.index(after: index)
            }
            runs.append((text: String(line[start..<index]), isWord: isWord))
        }
        return runs
    }

    /// Layer colors from Settings, at the same translucent fill opacity
    /// the on-page highlight uses (0.30, so the text stays readable).
    private var wordColor: Color {
        Color(HighlightColors.nsColor(hex: wordHex, alpha: HighlightColors.fillAlpha, fallbackHex: HighlightColors.wordDefaultHex))
    }
    private var sentenceColor: Color {
        Color(HighlightColors.nsColor(hex: sentenceHex, alpha: HighlightColors.fillAlpha, fallbackHex: HighlightColors.sentenceDefaultHex))
    }
    private var clusterColor: Color {
        Color(HighlightColors.nsColor(hex: clusterHex, alpha: HighlightColors.fillAlpha, fallbackHex: HighlightColors.clusterDefaultHex))
    }
}
