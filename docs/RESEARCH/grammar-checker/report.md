# Grammar Checker for TransPeek — Research Report

- **Date:** 2026-12-08
- **Scope:** research only, no code. Triggered by Manh (chat TTS, 2026-12-08): check whether to add a grammar checker to TransPeek, learning from Grammarly (https://www.grammarly.com/) and Harper (https://github.com/Automattic/harper).
- **Status:** ready for Manh's decision. Synced to `docs/RESEARCH/grammar-checker/report.md` on 2026-12-08. Updated 2026-12-08: added extension appendix (§8) and Manh's input-underline preference (§7).

## 1. What Grammarly offers — and what TransPeek can actually use

Grammarly is the best-known writing assistant. It checks grammar, spelling, and punctuation in real time, underlines errors (red = correctness, blue = clarity/tone), and shows a suggestion card with a short explanation for each error. Free covers basic grammar, spelling, punctuation, and tone detection (plus 100 AI prompts/month). Pro (about $12/month billed annually, $30/month monthly) adds full-sentence rewrites, tone adjustment, plagiarism detection, and AI-text detection.

**The decisive fact: Grammarly cannot be embedded in TransPeek.** Its Text Editor SDK — the only way a third-party app could put Grammarly inside its own text fields — was discontinued on January 10, 2024, and stopped working in apps that used it. Grammarly has offered no public grammar-checking API since. Its current APIs (Writing Score, AI Detection, Plagiarism Detection) are scoring/detection services, not inline grammar correction. Grammarly is also cloud-only: every text is sent to its servers.

**Language note (corrects an old assumption):** Grammarly is no longer English-only. Since a 2026 expansion it offers basic spelling and grammar checks (red underlines) in 24 languages, including Vietnamese (beta); advanced clarity, tone, and rewrites stay English-first (plus Spanish, French, German, Portuguese, Italian on paid plans). This does not change the verdict — there is still no API — but it means "Grammarly can't check Vietnamese" is no longer true.

**What to take from Grammarly: UX ideas only.** Red underlines on errors, one-click accept on a suggestion card, a short rule explanation with each fix, and a single status indicator with an error count. No code, no API, no account. Extension details in §8.

## 2. What Harper offers

Harper (Automattic/harper, Apache-2.0, ~18,000 stars, created 2023) is an offline, privacy-first English grammar checker written in Rust. Its README states the motivation plainly: Grammarly was too expensive, too overbearing, and a privacy problem (everything written is sent to its servers); LanguageTool was too slow and too heavy (seconds to lint, ~16 GB n-gram data, gigabytes of RAM). Harper lints a document in about 10 milliseconds and uses under 1/50th of LanguageTool's memory, fully offline.

- **How it works:** a rule-based linter, not AI. `harper-core` holds hundreds of small lint rules (spelling from a built-in dictionary, plus pattern rules such as `an_a`, `to_two_too`, `theyre_confusions`, `repeated_words`, `comma_fixes`, `oxford_commas`, missing articles, pronoun confusion) plus part-of-speech tagging. Each lint returns the error span, a message, and a suggested replacement.
- **Language support: English only, today.** The README says so directly ("Harper currently only supports English, but the core is extensible"). No Vietnamese, no other language.
- **How a desktop app embeds it:** three doors, all open. (1) `harper-ls` — a Language Server (LSP): run it as a small subprocess, send the text over standard input/output as JSON-RPC, receive diagnostics with spans and suggestions. This is the most portable route: no Rust code in the app, no foreign-function interface, same approach on macOS and Windows. (2) `harper-core` as a Rust crate, exposed to Swift/C# through a C-compatible library — more native, more build work (Rust toolchain in CI, a bridging layer). (3) `harper-wasm` / `harper.js` for web use, and a `harper-cli` for the command line — not the right shape for a native panel.
- **What it cannot do:** it is rule-based, so it catches common errors well and complex, nuanced, or deeply ungrammatical sentences poorly — Grammarly's AI would catch more. No tone detection, no clarity rewrites, no full-sentence rewrites, no plagiarism check, no explanations as rich as Grammarly's. Informal text can produce false positives. It is English-only, so it is silent on Vietnamese text.

## 3. Comparison

| | Grammarly | Harper |
|---|---|---|
| What it checks | Grammar, spelling, punctuation, tone, clarity, rewrites (AI) | Spelling + common grammar patterns (rules) |
| Languages | English (deep) + 24 languages basic, incl. Vietnamese (beta) | English only |
| Offline / privacy | No — cloud, text leaves the device | Yes — fully offline, no network |
| Embed in a desktop app | **No** — SDK dead since Jan 2024, no public grammar API | **Yes** — `harper-ls` (LSP subprocess), `harper-core` crate, WASM |
| License / cost | Proprietary, subscription ($12/mo annual) | Apache-2.0, free |
| Speed | ~4 s per check (per Harper's comparison) | ~10 ms |
| Fit for TransPeek | UX reference only | The engine to use |

**Verdict: use Harper as the engine, copy Grammarly's UX.** Grammarly decides what good looks like; Harper is the part that can actually ship inside a free, offline desktop app.

## 4. Which text does it check? The SOURCE text, in English

**Recommendation: check the source text (what the user selected or typed), not the translation.**

1. **Learning value.** The user is learning English. The English they are reading (or writing in the input box) is the text they can learn from: the checker flags *their* English and shows the correction. Checking the machine-translated output teaches nothing — its "errors" would be translation artifacts, not the user's mistakes.
2. **Feasibility.** Harper checks English only. If the source is Vietnamese (user translating VI → EN), there is simply nothing to check — the card says so and stays quiet. Checking a Vietnamese translation is not an option with either source.
3. **Consistency.** The source text is the user's text; the translation is the app's output. A grammar checker checks the user's writing, not the app's own output.
4. **It also works when reading, not just writing.** English text the user is reading often contains errors too; seeing the correction teaches the right form. And the user can type their own English sentence into the input box to check it directly — that is the most direct use case.

**Rule:** run the checker only when the source language is English (or auto-detected English). Otherwise the card shows a neutral "Checks English text" state. Mixed EN+VI source (the auto-switch work) is a later refinement: lint only the English segments.

## 5. UX design — placement and the three questions

**Placement (as Manh sketched):** a "Grammar checker" card at the end of the provider list in the center panel, inside the results ScrollView, after the last provider card. It behaves like a provider card (collapsible header, same width, same text size) but it is not a provider: it checks the source text, not a translation, so it never sits inside a provider card and never changes order with them.

**Card anatomy:**
- Header: name "Grammar checker" + status check + on/off toggle (see (a)).
- Body (on, errors found): one row per error — the wrong phrase quoted, an arrow, the suggested fix, and a one-line rule note. Tapping a row copies that fix.
- Body (on, no errors): "No grammar errors found."
- Body (on, source not English): "Checks English text — the source is not English."
- Bottom row: Copy corrected text (the whole source text with all fixes applied). No speaker in v1; hearing the corrected sentence is a cheap later addition since TTS already exists.

### (a) Separate toggle, or merge status into the check? — SEPARATE toggle

Put a small on/off switch in the card header, next to the status check. Do not merge them.

- One control must mean one thing. The check is a **status** (it changes with the text: green = clean, red = N errors). The switch is a **setting** (whether the checker runs at all). Merging them makes one icon mean two different things, and the user cannot tell "off" apart from "on, nothing found".
- Clicking the status check must do its own job: expand the card and show the error list. If the same click also toggled the feature, users would turn the checker off by accident while trying to read their errors.
- The panel already has room: the provider card header already holds name + status, and the switch is a small standard control, the same kind Settings already uses.
- Layout: `[Grammar checker]  [✓ green / ✗ red + N / ○ gray]  [toggle]`. The status check sits left of the toggle, never under it.

### (b) Two or three providers enabled at once? — the grammar card stays last

Yes, as Manh said: the grammar card is pinned at the bottom of the results list whenever it is enabled, independent of how many providers are on or in what order. It does not belong to any provider, so provider count and order never move it. Collapsing a provider card does not collapse the grammar card.

### (c) When NOT enabled: gray header, or hide entirely? — GRAY HEADER, never hidden

Show a collapsed header-only card: name + gray check + "Off" + the toggle. Do not hide it.

- Hiding it makes re-enabling slow: the user must open Settings to turn it back on, and will forget the feature exists. The user flagged exactly this ("tắt ẩn hẳn thì lại khó bật nhanh").
- A collapsed header costs one row (~30 px) and uses the panel's existing collapse pattern (a collapsed provider card is header-only and the panel shrinks — already locked behavior), so it adds no new layout idea.
- Three states, no ambiguity: gray check + toggle off = off; green check + toggle on = on, clean; red check + toggle on = on, N errors. The toggle makes the off state explicit, so gray can never be mistaken for "checked, no errors".
- Default: off. A new card should not surprise users by growing the panel; the gray header is the discovery path, and one tap turns it on. Add a Settings toggle to hide the header entirely for users who never want it (optional, v1 or later).

## 6. Difficulty and order

| | Difficulty | Why |
|---|---|---|
| macOS | Low–medium | `harper-ls` is a small cross-platform binary: bundle it, spawn it as a subprocess, speak LSP over stdio, map diagnostics to the source text. No Rust in the Swift codebase, no new permission, no network. Main work is the card UI + "Copy corrected text" + toggle/Settings plumbing. |
| Windows | Low–medium | Same `harper-ls` approach (Windows build), same LSP messages; C# spawns a process and speaks JSON-RPC over stdio the same way. Slightly more work than mac only in process management and shipping the exe alongside the app. No native Windows grammar API exists for this. |
| Cross-cutting | Small | Error-list UI, per-error copy, corrected-text assembly (applying all fixes to the source), the neutral "not English" state. |

**Suggested order:** mac first (proves the UX and the `harper-ls` plumbing), Windows follows — the same order as usual. This is a new feature, not a fix: it goes into the queue after the current post-reset work, only when Manh says so. No Pro decision is implied here — the engine is free and offline, so the feature can be free; if Manh wants it Pro-gated later, that is a separate call.

## 7. Limits and open questions

- Harper is rule-based: it will miss errors Grammarly's AI would catch, and may flag informal text. Set expectations in the card copy ("common errors") rather than promising Grammarly-level coverage.
- Harper is English-only: Vietnamese source text gets no check. That is acceptable — the value is in the user's English — but the card must say so plainly instead of showing a misleading green check.
- The checker runs on the source text as captured/typed. Very long selections should be capped (lint is ~10 ms, so this is a UI concern, not a speed one).
- **Decided (Manh 2026-12-08): input-box underline is preferred.** When the checker is on, errors get a red WAVY underline in the input box (like Microsoft Word's wavy red line, not a straight line); the checker card shows the correct grammar / suggestions. Card-only display (errors listed only in the checker card) is the fallback if input highlighting is not done. Details deferred ("tính sau"). The checker may later hold content in more places than the card.
- **Porting scope deferred:** which Grammarly/Harper features to port will be decided after Manh reinstalls both apps and reviews them himself.
- Open: default on or off — this report recommends off (see §5c); Manh decides.

## 8. Appendix — Grammarly browser extension: what to copy

- **What was inspected (2026-12-08):** Chrome Web Store listing for "Grammarly: AI Writing Assistant and Grammar Checker App" — extension ID `kbfnbcaeplbcioakkpcpgfkobkghlhen` (verified from the store URL itself), version 14.1276.0, ~41.7 MiB, 43M users, 4.5★ (43K ratings). The direct .crx download was BLOCKED (the VM egress proxy returns 403 for `clients2.google.com`), so the extension's own source code was NOT read. Findings below come from Grammarly's own support docs, its engineering blog, and independent reviews. A .crx can be pulled later from a real browser (e.g. the "Get CRX" extension) if the actual source needs reading.
- **How it checks:** text typed in any field is sent to Grammarly's servers; suggestions come back as ranges. Cloud-only, same as the web product — no offline mode.
- **Underlines — the mechanism (Grammarly engineering blog, "Making Grammarly Feel Native On Every Website", 2019, updated 2022):**
  - Old way: wrap each error span in a `<g>` node inside the field (`class="gr_ gr_4 gr-alert gr_spell"`, `data-gramm_id`, `data-gramm="true"`, `spellcheck="false"`). Problems: it pollutes the field's content (underlines could be sent inside an email, crash site code), and rich-text editors (ProseMirror, Quill.js, Draft.js) started blocking Grammarly.
  - New way: draw underlines OUTSIDE the field — a separate `<highlights>` container as the last element of `<body>`, each underline a `position: fixed` element placed exactly over its text fragment, coordinates from `Range.getClientRects()`. The field's DOM stays untouched. Prototype under 200 lines of code. The blog's prototype drew plain 3 px red bars (`background: rgba(255, 0, 0, 0.5)`); the shipped visual is a colored underline per category.
  - Tracking: no event fires when a field moves or resizes, so the extension combines `getBoundingClientRect()` + `getComputedStyle()` checks, `IntersectionObserver`, sparing `MutationObserver`, key/mouse-event heuristics, and a ~1 s polling fallback. Performance warning from the blog: calling `getBoundingClientRect()` 60×/s on Facebook can consume >90% CPU — so underlines are positioned relative to the field and only recalculated when content/size changes; scrolling just moves the container.
  - Limits: underlines can be clipped by overflowing containers or covered by pop-ups and sticky headers; the fix (moving the underlines container closer to the field) risks affecting page code. The blog's own words: no perfect solution so far.
- **Underline colours (support docs + reviews):** red = correctness (grammar, spelling, punctuation — critical); blue = clarity; green = engagement (Premium); purple = delivery/tone (Premium). In Google Docs: red = correctness, gray = style-guide suggestions. Reviewers describe the look as similar in spirit to Word's wiggly red line.
- **Suggestion cards:** hover (or click) an underline → a small card pops up with the suggested fix + a short explanation; click to accept, or dismiss. "Add to dictionary" for words flagged wrongly. Some suggestions never underline inline — they appear one at a time in a floating card opened from the field widget.
- **Field widget (status indicator):** a Grammarly "G" logo sits in the lower-right corner of the active text field; it spins while checking, then shows the NUMBER of suggestions. Clicking it opens the floating suggestion card (movable). The extension does not initialize in text areas shorter than 38 px. The toolbar icon handles sign-in and per-site on/off.
- **Input fields vs page text:** the extension only works inside editable fields (textarea, input, contenteditable, plus special handling for Google Docs via a sidebar); it does NOT underline text on a read-only page. For TransPeek this maps to: underline in the input box (where the user types); the read-only captured/selected text lives in the checker card instead.
- **What is portable to TransPeek:**
  1. The OVERLAY idea — draw underlines in a separate layer positioned over the text (via text-range rects), never by mutating the text itself. On macOS that is an `NSAttributedString` underline attribute on the input's own text view (simpler than the browser case: TransPeek owns its input box), or a transparent overlay view; on Windows the equivalent is underline formatting in `TextBox`/`RichEditBox`. Either way the text stays clean.
  2. The widget pattern — a small status indicator attached to the input (error count) that opens the suggestion list on click; hover an underline → inline suggestion card with Accept/Dismiss.
  3. The colour code — red for correctness only in v1 (Harper only finds correctness issues anyway); blue/green/purple need an AI engine TransPeek doesn't have.
  4. The performance lesson — don't re-measure text geometry on every keystroke or scroll; recalculate underline positions only when the text changes, move the overlay on scroll.
  5. "Add to dictionary" / dismiss — a per-word ignore so the same false positive doesn't reappear. Cheap, and it teaches the checker the user's vocabulary.
- **What is NOT portable:** the cloud checking itself (no API, text leaves the device); the DOM-wrapping old approach (TransPeek owns its input box, so it doesn't need it — and shouldn't copy it).

## 9. Sources

- Grammarly — https://www.grammarly.com/ (features, Free vs Pro)
- Grammarly, multilingual support (24 languages incl. Vietnamese, beta) — https://www.grammarly.com/languages and https://www.grammarly.com/blog/product/multilingual-support-in-additional-languages/
- Grammarly support, "Introducing Multilingual Suggestions" — https://support.grammarly.com/hc/en-us/articles/39345737251469-Introducing-Multilingual-Suggestions
- Grammarly Text Editor SDK discontinued Jan 10, 2024 (multiple reports, incl. Grammarly's own blog) — https://www.grammarly.com/blog/company/general-availability-grammarly-text-editor-sdk/
- Harper repo + README (English only, offline, Rust) — https://github.com/Automattic/harper (HEAD `62d643c`, 2026-12-07; ~18,000 stars; Apache-2.0)
- Harper comparison (10 ms vs LanguageTool 650 ms vs Grammarly 4,000 ms; LSP support) — https://github.com/Automattic/harper/blob/master/COMPARISON.md
- Harper lint rules — https://github.com/Automattic/harper/tree/master/harper-core/src/linting
- TransPeek mac, panel UX spec (provider cards, collapsible headers, speaker/Copy at card bottom) — `TranManhTuanLabs/TransPeek`, `docs/UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`
- TransPeek-Windows, panel UX spec (same card structure) — `TranManhTuanLabs/TransPeek-Windows`, `docs/UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`
- Grammarly browser extension, Chrome Web Store listing (ID `kbfnbcaeplbcioakkpcpgfkobkghlhen`, v14.1276.0, ~41.7 MiB, 43M users) — https://chromewebstore.google.com/detail/grammarly-ai-writing-and/kbfnbcaeplbcioakkpcpgfkobkghlhen/
- Grammarly, "Making Grammarly Feel Native On Every Website" (engineering blog, 2019, updated 2022 — underline overlay architecture) — https://www.grammarly.com/blog/engineering/making-grammarly-feel-native-on-every-website/
- Grammarly, browser extension user guide (field widget, suggestion cards, 38 px minimum) — https://support.grammarly.com/hc/en-us/articles/115000091592-Grammarly-s-browser-extension-user-guide
- Direct .crx download attempted 2026-12-08 via clients2.google.com — blocked by the VM egress proxy (403); extension source not read. A .crx can be pulled later from a real browser (e.g. the "Get CRX" extension) if the actual source needs reading.
