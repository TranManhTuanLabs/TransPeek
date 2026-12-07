# Grammar Checker for TransPeek — Research Report

- **Date:** 2026-12-08
- **Scope:** research only, no code. Triggered by Manh (chat TTS, 2026-12-08): check whether to add a grammar checker to TransPeek, learning from Grammarly (https://www.grammarly.com/) and Harper (https://github.com/Automattic/harper).
- **Status:** ready for Manh's decision. Synced to `docs/RESEARCH/grammar-checker/report.md` on 2026-12-08. Updated 2026-12-08: added extension appendix and Manh's input-underline preference; added language-support section (§4, old §§4–9 renumbered §§5–10).

## 1. What Grammarly offers — and what TransPeek can actually use

Grammarly is the best-known writing assistant. It checks grammar, spelling, and punctuation in real time, underlines errors (red = correctness, blue = clarity/tone), and shows a suggestion card with a short explanation for each error. Free covers basic grammar, spelling, punctuation, and tone detection (plus 100 AI prompts/month). Pro (about $12/month billed annually, $30/month monthly) adds full-sentence rewrites, tone adjustment, plagiarism detection, and AI-text detection.

**The decisive fact: Grammarly cannot be embedded in TransPeek.** Its Text Editor SDK — the only way a third-party app could put Grammarly inside its own text fields — was discontinued on January 10, 2024, and stopped working in apps that used it. Grammarly has offered no public grammar-checking API since. Its current APIs (Writing Score, AI Detection, Plagiarism Detection) are scoring/detection services, not inline grammar correction. Grammarly is also cloud-only: every text is sent to its servers.

**Language note (corrects an old assumption):** Grammarly is no longer English-only. Since a 2026 expansion it offers basic spelling and grammar checks (red underlines) in 23 languages, including Vietnamese (beta) — Grammarly's own languages page counts 23 in its FAQ text, and its table shows Chinese as well; advanced clarity, tone, and rewrites stay limited to English, Spanish, French, German, Portuguese, and Italian on paid plans (free users get 3 advanced suggestions a day). This does not change the verdict — there is still no API — but it means "Grammarly can't check Vietnamese" is no longer true. Full language comparison in §4.

**What to take from Grammarly: UX ideas only.** Red underlines on errors, one-click accept on a suggestion card, a short rule explanation with each fix, and a single status indicator with an error count. No code, no API, no account. Extension details in §9.

## 2. What Harper offers

Harper (Automattic/harper, Apache-2.0, ~18,000 stars, created 2023) is an offline, privacy-first English grammar checker written in Rust. Its README states the motivation plainly: Grammarly was too expensive, too overbearing, and a privacy problem (everything written is sent to its servers); LanguageTool was too slow and too heavy (seconds to lint, ~16 GB n-gram data, gigabytes of RAM). Harper lints a document in about 10 milliseconds and uses under 1/50th of LanguageTool's memory, fully offline.

- **How it works:** a rule-based linter, not AI. `harper-core` holds hundreds of small lint rules (spelling from a built-in dictionary, plus pattern rules such as `an_a`, `to_two_too`, `theyre_confusions`, `repeated_words`, `comma_fixes`, `oxford_commas`, missing articles, pronoun confusion) plus part-of-speech tagging. Each lint returns the error span, a message, and a suggested replacement.
- **Language support: English only, today.** The README says so directly ("Harper currently only supports English, but the core is extensible"). No Vietnamese, no other language. Five English dialects: American, British, Australian, Canadian, Indian. What "extensible" would actually take — and why no language is in progress — is in §4.
- **How a desktop app embeds it:** three doors, all open. (1) `harper-ls` — a Language Server (LSP): run it as a small subprocess, send the text over standard input/output as JSON-RPC, receive diagnostics with spans and suggestions. This is the most portable route: no Rust code in the app, no foreign-function interface, same approach on macOS and Windows. (2) `harper-core` as a Rust crate, exposed to Swift/C# through a C-compatible library — more native, more build work (Rust toolchain in CI, a bridging layer). (3) `harper-wasm` / `harper.js` for web use, and a `harper-cli` for the command line — not the right shape for a native panel.
- **What it cannot do:** it is rule-based, so it catches common errors well and complex, nuanced, or deeply ungrammatical sentences poorly — Grammarly's AI would catch more. No tone detection, no clarity rewrites, no full-sentence rewrites, no plagiarism check, no explanations as rich as Grammarly's. Informal text can produce false positives. It is English-only, so it is silent on Vietnamese text (see §4).

## 3. Comparison

| | Grammarly | Harper | LanguageTool |
|---|---|---|---|
| What it checks | Grammar, spelling, punctuation, tone, clarity, rewrites (AI) | Spelling + common grammar patterns (rules) | Grammar, spelling, punctuation, style (rules + optional n-grams; AI features are Premium-only) |
| Languages | English (deep) + 23 basic, incl. Vietnamese (beta); advanced only in 6 | English only (5 dialects) | 31 languages; deep in 7 (EN, DE, FR, ES, NL, PL, PT); **no Vietnamese, no Korean** |
| Offline / privacy | No — cloud, text leaves the device | Yes — fully offline, no network | Yes if self-hosted (local Java server); public API is cloud |
| Embed in a desktop app | **No** — SDK dead since Jan 2024, no public grammar API | **Yes** — `harper-ls` (LSP subprocess), `harper-core` crate, WASM | **Yes, heavy** — local HTTP server (Java 17+, ~250 MB download, ~700 MB RAM); or public API |
| License / cost | Proprietary, subscription ($12/mo annual) | Apache-2.0, free | LGPL-2.1 core, free (Premium checks closed) |
| Speed | ~4 s per check (per Harper's comparison) | ~10 ms | ~650 ms (per Harper's comparison) |
| Fit for TransPeek | UX reference only | The engine to use first (English) | Second engine later, for European languages |

**Verdict: Harper first for English; LanguageTool as a later second engine for other European languages; Grammarly stays UX-only.** Grammarly decides what good looks like; Harper is the part that can actually ship inside a free, offline desktop app on day one. LanguageTool is the only open engine with real multi-language coverage — but it is heavy (Java server, ~250 MB, ~700 MB RAM) and still doesn't cover Vietnamese or Korean, so it is a Phase-3 addition, not the starting point. Vietnamese grammar has no engine in any of the three — see §4.

## 4. Language support — English only, or multi-language?

**Short answer: English first, multi-language later — and Vietnamese, the language Manh most wants second, is the hardest one to cover, because no open engine checks it at all.**

### 4.1 What each engine actually covers

**Harper — English only (5 dialects).** README: "Harper currently only supports English, but the core is extensible to support other languages." Dialects: American, British, Australian, Canadian, Indian. No other natural language exists, and none is in progress (checked 2026-12-08). The only "add a language" guides in the project are about *programming* languages (tree-sitter comment extraction) — not natural languages — so "extensible" has no documented path for a new human language. What it would actually take: a full dictionary/wordlist for the language, a part-of-speech tagger trained on that language's corpus (`harper-brill` is English-trained), and a whole new rule set — Harper's rules are English-specific (a/an, their/there/they're, articles, pronoun confusion). That is months of work by someone who knows the language, not a config change; nobody has done it, and the maintainers want English excellent first. One useful detail for TransPeek: `harper-ls` already has an `isolateEnglish` setting (new, unstable) that lints only the English in a mixed-language document — exactly the mixed EN+VI text TransPeek already handles in auto-switch.

**Grammarly — 23 languages, but only English is deep.** Grammarly's own languages page (Dec 2026): red underlines (spelling + basic grammar) are free in all supported languages; blue underlines (advanced grammar, clarity, fluency, tone) only in English, Spanish, French, German, Portuguese, Italian — paid, free users get 3 a day. Paragraph rewrites in the same 6. The list: English, Spanish, French, German, Portuguese, Italian, Turkish, Polish, Dutch, Czech, Vietnamese, Hungarian, Swedish, Romanian, Indonesian, Slovak, Danish, Finnish, Norwegian, Ukrainian, Korean, Tagalog, Hindi — the page's FAQ counts 23 including English and its table adds Chinese. Vietnamese is basic/beta. Auto-detection, and several languages in one document. This does not change the verdict: still no public API, still cloud-only — coverage alone doesn't make it usable.

**LanguageTool — 31 languages, but not Vietnamese, not Korean.** Official help page (list as of March 2026): 31 languages. Deepest (main languages, plus 20,000+ Premium extra checks): English, German, French, Spanish, Dutch, Polish, Portuguese. Also: Arabic, Asturian, Belarusian, Breton, Catalan, Chinese, Crimean Tatar, Danish, Esperanto, Galician, Greek, Irish, Italian, Japanese, Khmer, Persian, Romanian, Russian, Slovak, Slovenian, Swedish, Tagalog, Tamil, Ukrainian. **No Vietnamese. No Korean. No Hindi.** (One third-party review claims a "decent" Vietnamese check — that contradicts the official list; treat it as wrong.) Chinese, Japanese, Persian and Tamil have grammar rules but no spell check. Depth varies hugely by language — English has thousands of rules, smaller languages far fewer (the project publishes per-language rule counts). Free version: same languages; the 2,000-character limit applies to the free web editor, not to a self-hosted server.

### 4.2 How LanguageTool would actually run inside TransPeek

- Java 17+ required (since v6.6). Two routes: (a) embed the HTTP server — `java -cp languagetool-server.jar org.languagetool.server.HTTPServer --port 8010`, REST `POST /v2/check`; the project itself recommends the HTTP server over embedding the Java API. (b) Use the public cloud API — free tier, rate-limited, text leaves the device (same privacy trade as Grammarly).
- Cost: release download ~250 MB; base server heap 512 MB–1 GB (measured 700 MB–1 GB for a single user); with n-gram data 2–4 GB RAM and ~16–18 GB disk for a couple of languages. N-grams are optional — they improve confused-word detection; the rule engine works without them.
- Speed: ~650 ms per check (Harper's COMPARISON.md); real-world under a second on a small VPS, ~2.5 s on a Raspberry Pi 4. Fine for a panel card (debounced, not per keystroke), but a different league from Harper's 10 ms.
- License: LGPL-2.1 for the open core. Premium-only checks (20,000+ for the 7 main languages, AI features) are not open source.
- LSP: no official language server; the community `ltex-ls` wraps it — so TransPeek would talk HTTP to a local Java server, a second subprocess beside `harper-ls`, with different message shapes.
- Note: since March 2026 the official browser extension works only with Premium (per a 2026 review) — the open core stays free, but the ecosystem is drifting toward paid.

### 4.3 What else exists (one line each)

- Spelling-only engines (Hunspell, macOS `NSSpellChecker`, Windows Spell Checking API): dictionaries for many languages — a Vietnamese Hunspell dictionary exists (`hunspell-vi`, ~283 kB, GPL-2.0) — but spelling only, no grammar. They can complement a grammar engine, never replace it.
- Microsoft Editor / Edge spellcheck: cloud service, no public embedding API for third-party apps.
- Vale (Go, open source): prose linter with custom rules; style-focused, English-first, no built-in grammar rules per language.
- textlint (JS): pluggable linting framework; rules mostly English/Japanese.

### 4.4 Recommendation — the realistic multi-language path

- **Phase 1 (now): Harper for English.** The app's learning value is English, and English is the UI's base language. Ship the checker English-only, with the card honest about it ("Checks English text").
- **Phase 2 (when the UI adds Vietnamese): do NOT expect a Vietnamese grammar engine.** None exists in the open: Harper has no Vietnamese, LanguageTool has no Vietnamese, Grammarly's Vietnamese is basic/beta and has no API. For Vietnamese text the card stays in its neutral state. What *can* be offered for Vietnamese users is spelling: a Vietnamese Hunspell dictionary (or the OS spell checker) catches typos — a smaller, honest feature, decided separately.
- **Phase 3 (if demand appears for other European languages): add LanguageTool as a second engine, behind the same card.** It covers Spanish, French, German, Portuguese, Italian, Dutch, Polish, Russian, Ukrainian and more — the languages where its rule sets are deep. But weigh the cost first: +250 MB download, +700 MB RAM, a Java runtime to ship and keep updated, a second subprocess and API shape, ~650 ms per check. Only worth it when the user base in those languages is real, not hypothetical.
- **Hybrid model (the shape to build toward):** one "Grammar checker" card, one checker interface, two engines behind it — Harper for English (fast, offline, tiny), LanguageTool for other supported languages (slow, heavy, only when the text is in one of its languages). Language detection picks the engine per text — TransPeek already knows the source language from the panel and the auto-switch work. Never run both engines on the same text.
- **What this means for the UI-language roadmap (EN → VI → zh-Hans/ko):** grammar coverage does NOT follow UI languages one-to-one. English is covered on day one. Vietnamese will not be covered by any engine for the foreseeable future — say so plainly rather than shipping a fake green check. Chinese: Grammarly basic and LanguageTool (rules, no spell check) exist, but neither is embeddable for free — Chinese grammar is a Phase-3 question at best. Korean: only Grammarly basic, no open engine — same. So the honest roadmap is: English now; European languages later via LanguageTool if demand proves out; Vietnamese/Chinese/Korean grammar stays out of scope until an engine exists.

## 5. Which text does it check? The SOURCE text, in English

**Recommendation: check the source text (what the user selected or typed), not the translation.**

1. **Learning value.** The user is learning English. The English they are reading (or writing in the input box) is the text they can learn from: the checker flags *their* English and shows the correction. Checking the machine-translated output teaches nothing — its "errors" would be translation artifacts, not the user's mistakes.
2. **Feasibility.** Harper checks English only in v1 (LanguageTool would cover other languages later — see §4 — but not Vietnamese). If the source is Vietnamese (user translating VI → EN), there is simply nothing to check — the card says so and stays quiet. Checking a Vietnamese translation is not an option with any engine.
3. **Consistency.** The source text is the user's text; the translation is the app's output. A grammar checker checks the user's writing, not the app's own output.
4. **It also works when reading, not just writing.** English text the user is reading often contains errors too; seeing the correction teaches the right form. And the user can type their own English sentence into the input box to check it directly — that is the most direct use case.

**Rule:** run the checker only when the source language is one the active engine covers — English in v1. Otherwise the card shows a neutral state naming the checked languages. Mixed EN+VI source (the auto-switch work): lint only the English segments — `harper-ls` already has an `isolateEnglish` setting for exactly this (new, unstable).

## 6. UX design — placement and the three questions

**Placement (as Manh sketched):** a "Grammar checker" card at the end of the provider list in the center panel, inside the results ScrollView, after the last provider card. It behaves like a provider card (collapsible header, same width, same text size) but it is not a provider: it checks the source text, not a translation, so it never sits inside a provider card and never changes order with them.

**Card anatomy:**
- Header: name "Grammar checker" + status check + on/off toggle (see (a)).
- Body (on, errors found): one row per error — the wrong phrase quoted, an arrow, the suggested fix, and a one-line rule note. Tapping a row copies that fix.
- Body (on, no errors): "No grammar errors found."
- Body (on, source not a checked language): "Checks English text — the source is not English." (v1; grows into a per-language state when a second engine lands.)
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

## 7. Difficulty and order

| | Difficulty | Why |
|---|---|---|
| macOS | Low–medium | `harper-ls` is a small cross-platform binary: bundle it, spawn it as a subprocess, speak LSP over stdio, map diagnostics to the source text. No Rust in the Swift codebase, no new permission, no network. Main work is the card UI + "Copy corrected text" + toggle/Settings plumbing. |
| Windows | Low–medium | Same `harper-ls` approach (Windows build), same LSP messages; C# spawns a process and speaks JSON-RPC over stdio the same way. Slightly more work than mac only in process management and shipping the exe alongside the app. No native Windows grammar API exists for this. |
| LanguageTool (second engine, later) | Medium–high | Java 17 runtime to ship, ~250 MB download, local HTTP server subprocess, ~700 MB RAM, ~650 ms/check; only for languages it covers (not Vietnamese/Korean). |
| Cross-cutting | Small | Error-list UI, per-error copy, corrected-text assembly (applying all fixes to the source), the neutral "not English" state. |

**Suggested order:** mac first (proves the UX and the `harper-ls` plumbing), Windows follows — the same order as usual. This is a new feature, not a fix: it goes into the queue after the current post-reset work, only when Manh says so. No Pro decision is implied here — the engine is free and offline, so the feature can be free; if Manh wants it Pro-gated later, that is a separate call. Multi-language via LanguageTool is Phase 3 (see §4.4) — only if demand in those languages proves out.

## 8. Limits and open questions

- Harper is rule-based: it will miss errors Grammarly's AI would catch, and may flag informal text. Set expectations in the card copy ("common errors") rather than promising Grammarly-level coverage.
- Harper is English-only, and no open engine covers Vietnamese or Korean (see §4). Vietnamese source text gets no check. That is acceptable — the value is in the user's English — but the card must say so plainly instead of showing a misleading green check.
- The checker runs on the source text as captured/typed. Very long selections should be capped (lint is ~10 ms, so this is a UI concern, not a speed one).
- **Decided (Manh 2026-12-08): input-box underline is preferred.** When the checker is on, errors get a red WAVY underline in the input box (like Microsoft Word's wavy red line, not a straight line); the checker card shows the correct grammar / suggestions. Card-only display (errors listed only in the checker card) is the fallback if input highlighting is not done. Details deferred ("tính sau"). The checker may later hold content in more places than the card.
- **Porting scope deferred:** which Grammarly/Harper features to port will be decided after Manh reinstalls both apps and reviews them himself.
- Open: default on or off — this report recommends off (see §6c); Manh decides.
- Open: when (if ever) to add LanguageTool as a second engine — needs real demand in Spanish/French/German/etc. first; the cost is a Java runtime + ~250 MB + ~700 MB RAM (see §4.2).

## 9. Appendix — Grammarly browser extension: what to copy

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

## 10. Sources

- Grammarly — https://www.grammarly.com/ (features, Free vs Pro)
- Grammarly, multilingual support (23 languages incl. Vietnamese, beta; red free in all, blue in 6) — https://www.grammarly.com/languages and https://www.grammarly.com/blog/product/multilingual-support-in-additional-languages/
- Grammarly support, "Introducing Multilingual Suggestions" — https://support.grammarly.com/hc/en-us/articles/39345737251469-Introducing-Multilingual-Suggestions
- Grammarly Text Editor SDK discontinued Jan 10, 2024 (multiple reports, incl. Grammarly's own blog) — https://www.grammarly.com/blog/company/general-availability-grammarly-text-editor-sdk/
- Harper repo + README (English only, offline, Rust) — https://github.com/Automattic/harper (HEAD `62d643c`, 2026-12-07; ~18,000 stars; Apache-2.0)
- Harper comparison (10 ms vs LanguageTool 650 ms vs Grammarly 4,000 ms; LSP support; multi-lingual column) — https://github.com/Automattic/harper/blob/master/COMPARISON.md
- Harper lint rules — https://github.com/Automattic/harper/tree/master/harper-core/src/linting
- Harper language-server docs (`isolateEnglish`, dictionaries) — https://writewithharper.com/docs/integrations/language-server
- LanguageTool, supported languages (official help page, list as of March 2026 — 31 languages; no Vietnamese, no Korean; Chinese/Japanese/Persian/Tamil no spell check) — https://help.languagetool.org/hc/en-us/articles/39254526141463-What-languages-does-LanguageTool-support
- LanguageTool repo + HTTP server embedding (Java 17+, `languagetool-server.jar`, REST `POST /v2/check`) — https://github.com/languagetool-org/languagetool
- LanguageTool self-hosting, measured numbers (~250 MB download, 512 MB–1 GB heap, 2–4 GB with n-grams, ~2.5 s/check on Raspberry Pi 4) — https://slopereviews.com/blog/free-self-hosted-alternatives-to-languagetool (hands-on test) and https://zeabur.com/templates/FZCNT8 (deploy guide, heap defaults)
- Hunspell Vietnamese dictionary (`hunspell-vi`, GPL-2.0, spelling only) — https://github.com/climov/hunspell-dictionaries/blob/HEAD/dictionaries/vi_VN/readme.md
- TransPeek mac, panel UX spec (provider cards, collapsible headers, speaker/Copy at card bottom) — `TranManhTuanLabs/TransPeek`, `docs/UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`
- TransPeek-Windows, panel UX spec (same card structure) — `TranManhTuanLabs/TransPeek-Windows`, `docs/UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`
- Grammarly browser extension, Chrome Web Store listing (ID `kbfnbcaeplbcioakkpcpgfkobkghlhen`, v14.1276.0, ~41.7 MiB, 43M users) — https://chromewebstore.google.com/detail/grammarly-ai-writing-and/kbfnbcaeplbcioakkpcpgfkobkghlhen/
- Grammarly, "Making Grammarly Feel Native On Every Website" (engineering blog, 2019, updated 2022 — underline overlay architecture) — https://www.grammarly.com/blog/engineering/making-grammarly-feel-native-on-every-website/
- Grammarly, browser extension user guide (field widget, suggestion cards, 38 px minimum) — https://support.grammarly.com/hc/en-us/articles/115000091592-Grammarly-s-browser-extension-user-guide
- Direct .crx download attempted 2026-12-08 via clients2.google.com — blocked by the VM egress proxy (403); extension source not read. A .crx can be pulled later from a real browser (e.g. the "Get CRX" extension) if the actual source needs reading.
