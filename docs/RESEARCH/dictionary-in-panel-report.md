# Dictionary Lookup Inside the Panel — Research Report

- Date: 2026-12-08
- Sources: 2 Chrome extensions sent by Manh via Google Drive ("Cambridge Dictionary Lookup" v1.2, "All-in-One Cambridge Dictionary" v1.1.0); TransPeek mac + Windows dictionary code on main (08/12/2026); SeeLess dictionary report for the APK analysis (see below).
- Updated: 2026-12-31 — #560 live feedback: mobile Safari user agent for responsive narrow-panel pages, Back walks web history with X closing to translation, bordered Back/X buttons like Windows, media pauses on close/switch, persistent dictionary cookies with header settings menu (mobile/desktop identity, clear data), custom 3pt horizontal scrollbar always visible below favicons, tab swipe locked only over dictionary content (title/header still switch) (§4.9).
- Updated: 2026-12-31 — #557 live feedback: selector popover clicks count as inside the panel even when unpinned; In app page starts directly below the TransPeek title, slogan/hint covered (§4.9).
- Updated: 2026-12-27 — Settings Dictionary tab shows the shared panel favicon left of each link (§4.9, Manh).
- Updated: 2026-12-23 — open-mode selector button at the end of the favicon row (§4.9, Manh via Windows).
- Updated: 2026-12-22 — Quick panel / instantly translate frame added (§5, Manh decisions 2026-12-22), with measured ENVI blue-panel values replacing the provisional size (§5.3, measured 2026-12-22) and content corrected to translated target text only, no buttons or dictionary-links row (Manh, 2026-12-22); 2026-12-21 module-boundary principle (§4.8).
- Updated: 2026-12-21 — module-boundary principle added (§4.8); Manh approved building gate 0 + step 1 on branch `feature/dictionary-wkwebview`, with a third open mode **In popup browser** as the new default (§4.9).
- Status: building on branch `feature/dictionary-wkwebview` (gate 0 + step 1 + popup mode + Quick panel §5, Manh approved same-branch 2026-12-22), not merged, awaiting Manh live test. Planned UX spec, layout approved by Manh 08/12/2026; code only when Manh says so. It becomes the confirmed architecture + UX after the embedded WebView is tested and found stable (like the Android WebView) — until that test, it stays a plan, not a promise. Mac first, Windows follows. New feature, after the current post-reset work, only when Manh says so.
- Plan: §4.7 — gate 0 is the WebView stability test; then mac step 1, Windows step 2, optional history step 3.
- Headline: **both files Manh sent are Chrome extensions (.crx v3), not APKs** — neither measures web content height (Lookup uses a fixed 83% height ratio, All-in-One a fixed 500×610, user-configurable). There is no content-height formula to copy: the in-panel WebView fills the panel at its current size and the page scrolls inside. Plan: **in-app WebView as the default** (WKWebView on mac, WebView2 on Windows), external browser kept as a choice; the dictionary **temporarily replaces the center tab's content** (no new dot, no new tab), with an app-drawn Back button top-left walking web history and X returning to the translation; the lookup session ends on X or the panel hiding; horizontal tab swipe is locked only over the dictionary page content; title/header rows still switch tabs.

> The Android APK analysis ("Connect Cambridge Dictionaries" v10.0, `com.deneme.myswipe`) lives in the SeeLess report: `TranManhTuanLabs/SeeLess-AI-Speech`, `docs/RESEARCH/BAO-CAO-TU-DIEN-APK.md` (§A–§C). This doc covers only the two extensions and the TransPeek in-panel plan.

---

## 1. The two extensions Manh sent — Chrome extensions, not APKs

Correction first: both Drive files are **Chrome extensions (.crx v3)**, not APKs — verified by the `Cr24` magic bytes at the start of each file + `manifest.json` inside. Neither file is the `com.deneme.myswipe` v10.0 APK analyzed in the SeeLess report §A (the file `Connect Cambridge Dictionary_10.0_APKPure.apk` Manh mentioned is that APK, but it was not among these two Drive links).

### 1.1. "Cambridge Dictionary Lookup" v1.2

| Item | Value |
|---|---|
| File type | Chrome extension, CRX v3 (45,096 bytes), Manifest V3 |
| Name / version | Cambridge Dictionary Lookup, 1.2 |
| Description | "Looks up the selected text on Cambridge Dictionary" |
| Permissions | `storage`, `contextMenus` — no permission to read page content |
| Ads / tracking | None |

How it works: no scraping, no API, no offline data — it just opens the Cambridge page in a browser popup window:
1. **Dictionary popup window** (`eventPage.js` + `popup.js` share one formula): `chrome.windows.create({type: "popup", url, top: 5, left: availWidth - availWidth/3, width: availWidth/3, height: availHeight/1.2})`, URL `https://dictionary.cambridge.org/search/english/direct/?q=<word>` (Cambridge's search endpoint, not the direct `/dictionary/english/<word>` URL).
2. **Popup height — the answer to Manh's question:** this extension does **not measure web content height**. The height is a fixed ratio: `availHeight / 1.2` ≈ **83% of the current browser window's height**; width = 1/3 of the width, docked right, top 5px. (Note: it reads `availWidth`/`availHeight` of the **current window** via `chrome.windows.getCurrent()` — from the right-click menu that is the browser window; from the extension's own popup, "current window" may be the popup itself; not verified by running it — either way the height is a fixed ratio, not measured content.)
3. **One popup at a time:** stores `last_popup_tabId`; on the next lookup it checks whether the old popup is still alive, closes it if so, then opens the new one.
4. **Entry points:** (a) toolbar popup: search box (320px wide) + recent-words table (max 15 words, `chrome.storage.sync`, click a word to look it up again, click × to delete); (b) right-click menu "Cambridge Lookup "%s"" on selected text.
5. **Small bug:** `popup.css` has `width: 320x;` — the unit `320x` is invalid so the browser ignores the line (the popup's actual width comes from the 320px table in the HTML).

### 1.2. "All-in-One Cambridge Dictionary" v1.1.0

| Item | Value |
|---|---|
| File type | Chrome extension, CRX v3 (36,627 bytes), Manifest V3 |
| Name / version | All-in-One Cambridge Dictionary, 1.1.0 |
| Description | "Instantly access 30+ Cambridge dictionaries on any website. Look up words via popup, right-click menu, hotkeys, or a floating icon." |
| Permissions | `contextMenus`, `storage`, `system.display` |
| Author | tutq8118 (Buy Me a Coffee link in the popup) |
| Ads / tracking | No ads, no analytics; has a Buy Me a Coffee donate link |

How it works: also just opens the Cambridge page in a popup window — no scraping, no API, no offline data:
1. **Dictionary popup window** (`background.js` → `lookupCambridge`): direct URL `https://dictionary.cambridge.org/dictionary/<dictionary>/<word>` (word lowercased + trimmed); special cases `british-grammar` → `/grammar/british-grammar/<word>`, `thesaurus` → `/thesaurus/<word>` — but these two branches are **not in the popup's dictionary menu**, so they are unreachable in practice (dead code, see item 6).
2. **Popup size — also fixed numbers, not measured content:** default **500×610 px**, user-changeable in the Options page (width/height inputs, min 300 max 1000; code clamps to 300–1920×1080), centered on the primary display (`chrome.system.display.getInfo`, the `isPrimary` display). One popup at a time (closes the old one, waits for it to close, then opens the new one).
3. **Auto-close on blur:** on by default (`autoCloseOnBlur: true`, switchable in Options) — click outside and the dictionary popup closes itself.
4. **Entry points (4):** (a) toolbar popup: search box + dictionary menu (26 entries: 4 definitions + 8 bilingual + 14 semi-bilingual, **including english-vietnamese**) + lookup history (max 20, `chrome.storage.local`, duplicate moves to top, click a word to look it up again, click × to delete); (b) right-click menu "All-in-One Cambridge Dictionary (<dictionary>): '%s'"; (c) floating icon on text selection (yellow circle 26px, max z-index, placed above the right edge of the selection, clamped inside the viewport, click to look up — very similar to TransPeek's float icon); (d) hotkey Ctrl+Shift+X (mac: Cmd+Shift+X).
5. **Toolbar popup:** fixed width 450px; height follows content, history limited to `max-height: 380px` + scroll (Chrome caps extension popups at 800×600 — that is the browser's ceiling, not measured by the extension).
6. **Dead code / notes:** `helper.js` contains an old copy of `lookupCambridge` (fixed 500×610, ignores Options) that nobody calls (only `capitalize` from it is imported by `index.js`; `background.js` has its own copy). The description says "30+ dictionaries" but the menu lists only 26 entries.

## 2. Popup height — the conclusion for Manh's question

**Neither extension measures web content height.** Both use fixed sizes or fixed ratios:
- Lookup: height = 83% of the browser window height (`availHeight/1.2`), width = 1/3, docked right.
- All-in-One: 500×610 by default, user-configurable 300–1000 in Options, centered on the screen.
- Toolbar popup: height follows content, with a ceiling (All-in-One: history max 380px + scroll; Chrome's 800×600 cap).

**Consequence for TransPeek:** there is no "web content height" formula to copy. TransPeek's panel already has its own size (default 420×450, min 400×450, max 600×800) — the embedded dictionary **fills the panel at its current size, and the web page scrolls inside**; the panel does not resize when the dictionary opens. If a separate dictionary window is ever wanted, Lookup's ratio is the starting point (83% height, 1/3 width, docked right).

## 3. What TransPeek can learn from the two extensions

- **Open the official page as-is, don't scrape:** both extensions just open Cambridge URLs — the durable, terms-safe way. The WebView in TransPeek also loads the page as-is, without scraping or hiding parts of it (unlike the fragile 2016 APK approach in the SeeLess report §A.2).
- **One lookup window at a time; a new lookup replaces the old one:** both close the old popup before opening a new one. In the TransPeek panel: a new lookup replaces the dictionary content already shown, no stacking; Back walks web history; X returns to the translation panel.
- **Lookup history:** Lookup keeps 15 words (synced), All-in-One keeps 20 (local), duplicates move to the top. TransPeek has no lookup history yet — optional addition later, not required for v1.
- **All-in-One's dictionary list:** 26 URL patterns `dictionary.cambridge.org/dictionary/<dictionary>/<word>` (including english-vietnamese) — usable as extra default links for TransPeek if Manh wants more dictionaries (today there are 5 default links).
- **Auto-close on blur (All-in-One):** TransPeek's panel already has similar auto-hide — nothing to add, just keep the behaviour consistent (see §4.3).
- **User-configurable size (All-in-One Options):** TransPeek needs no separate size inputs for the dictionary — the panel is already resizable to 600×800; a user who wants it wider drags the panel.
- **Floating icon on selection (All-in-One):** TransPeek already has the float icon — nothing to learn here.

---

## 4. Embedding plan: dictionary lookup inside the TransPeek panel (planned)

### 4.1. Current state (checked against real code, main 08/12/2026)

- Both mac (`Sources/UI/PopupPanel/DictionaryBarView.swift`, `DictionaryLink.swift`, `Sources/UI/Settings/DictionarySettingsView.swift`) and Windows (`src/TransPeek.Core/Dictionary/DictionaryLink.cs`, `src/TransPeek/Views/DictionaryBar.xaml(.cs)`, `src/TransPeek/Views/SettingsPages/DictionaryPage.xaml(.cs)`) are **mirrors of each other**: the same 5 default links (Oxford, Cambridge, Google, YouGlish, Cambridge Vi), `{word}`/`{text}` templates, identical URL building (first word lowercased, strict RFC 3986 percent-encoding), edit/delete/add/reset in the Dictionary tab of Settings.
- **Today a dictionary link opens the external browser:** mac `NSWorkspace.shared.open(url)`, Windows `Launcher.LaunchUriAsync(target)` — the user leaves the app. The link row only shows when there is text to look up (lookup text = the text selected in the panel, otherwise the source text the panel was opened with).
- Translation panel: default 420×450, min 400×450, max 600×800; 3 tabs (translation in the middle as default); the dictionary link row sits at the bottom of the panel; the link row is a no-swipe zone (decided 20/11).
- No setting yet for how links open (WebView vs external browser) — that is the new part of this plan.
- Direction already decided on SeeLess (07/12/2026, for reference): WebView as the main way (default), keep Custom Tab as a choice in Full, Lite is WebView only. TransPeek desktop has no Custom Tab (an Android API), so the choice here is WebView vs external browser.

### 4.2. Decision: display — in-app WebView (default), external browser kept as a choice

**Chosen: in-app WebView as the default.**

| Option | Assessment | Verdict |
|---|---|---|
| **In-app WebView (WKWebView mac / WebView2 Windows)** | Stays in the app, seamless experience as Manh wants ("no leaving the app"); works with every existing dictionary link (only needs the URL, no API); no scraping, no terms risk; mac adds no dependency (WKWebView is in the OS), Windows needs the WebView2 Runtime (present on Win 11 / updated Win 10; missing → fall back to the external browser — see §4.5) | **Main way** |
| External browser (as today) | Simplest, no extra code; but leaves the app and loses the reading context — exactly what Manh wants to stop | **Kept as a choice** in Settings (new default is WebView) |
| "Popup browser" of installed Chrome/Edge | On desktop there is no popup-window API for native apps like `chrome.windows.create` in extensions — opening Chrome/Edge with a URL is really just "open the external browser" (only differing in which browser). Adds nothing over the default browser, only browser-picker code | **Not done** |
| Native rendering (parse dictionary HTML into native UI) | Must scrape HTML by Cambridge's CSS classes — the fragile 2016 APK way (SeeLess report §A.2): breaks when the site redesigns + terms risk | **Not done** |
| Custom Tab | Android API, does not exist on macOS/Windows desktop | **Not applicable** |

### 4.3. Decision: layout — dictionary temporarily replaces the center tab's content (Manh, 08/12/2026)

**Chosen: when the user looks up a word from the center (translation) tab, the dictionary TEMPORARILY REPLACES the center tab's content.** The translation is hidden while looking up, preserved in memory, and restored exactly when the user goes back.

- **One lookup session, tied to the center tab:** the session ends on X or the panel hiding (click outside). Horizontal swipe over page content does not exit it; swipe over title/header rows switches tabs and ends it (see swipe lock below). After it ends, the center tab is back to its normal translation view with the 3 dots; to look up again, the user re-selects the word in the center tab and taps a dictionary link. (Manh, 08/12/2026.)
- **No new dot, no new tab:** the hub keeps its 3 tabs and 3 dots. The center dot stays lit while the dictionary is open — truthfully, because the user never left the center tab; the dictionary is a detour inside it. The right dot must NOT light (Manh, 08/12/2026): lighting it would suggest the dictionary is a tab the user can return to, but the session is already gone once they leave.
- **Back walks web history (Manh 2026-12-31, #560 feedback, Windows parity):** app-drawn Back top-left goes one page back in the WebView history and is disabled on the first page; X closes the session and restores the translation exactly as it was.
- **Horizontal swipe locked only over page content (Manh 2026-12-31, #560 feedback):** in the In app panel, horizontal swipe over the dictionary page belongs to the page and never switches tabs. Swipe over the title row and header row (pin/Back/gear/X) still switches tabs, ending the session and pausing media.
- The WebView fills the center tab's content area at the panel's current size; the page scrolls inside (no panel resize on open — see §2). The dots row and the panel frame are unchanged.
- New lookup while the dictionary is open: follow links inside the WebView (the Cambridge page has its own search box, so the user can look up another word without going back); to switch dictionary provider, tap another link in the bottom dictionary row.
- The URL loaded into the WebView is exactly `link.url(for: lookupText)` — the same URL the link row uses today, no new URL logic. (Lookup's `/search/english/direct/?q=` pattern is a fallback note if the direct `/dictionary/english/<word>` URL returns 404 — noted, not done in v1.)
- Panel auto-hide: keep the panel's existing behaviour (no special disabling while looking up — the panel still auto-hides on its usual timer; revisit later if it gets in the way, don't complicate v1.)

Why replacing the center instead of the right-panel slot (the option chosen earlier the same day, 02:21, before Manh stated the session rule): the session rule decides it — the lookup dies on any exit, so the translation is equally unreachable during lookup in both options (going back to it ends the session either way); the right slot's "translation one swipe away" advantage is not real. Replacing the center is also simpler (no slot-swapping, nothing about Fast Read's right slot is touched) and the dot indicator stays truthful (center lit, because the user never left the center tab). This matches Manh's first idea (hide the center content + Back top-left) and the SeeLess Lite precedent (replace content + self-drawn back button).

**Alternatives considered and not chosen (Manh proposed 03:16, Muse evaluated, Manh approved the verdict 03:25):**
- **Temporary right slot + gray dot:** the right dot lights gray while the dictionary occupies the right slot — gray means "temporarily to the right, not an official tab." It fixes the dot problem honestly (gray tells the truth where green would lie and dark would say nothing), but it does not fix the right slot's other problems (borrowing Fast Read's home, slot swap + restore), and it adds a new dot state users must learn (green = main tab, gray = temporary) on a small dot where gray vs green is hard to tell apart. Better than the plain right slot, still not the best. The gray dot is kept as an idea for later — if some future feature ever needs a temporary slot, gray is the honest indicator for it.
- **Embed replacing the middle frame of the current Read Lite:** the dictionary is shown inside the right tab (Lite read), replacing the middle reading frame, so the right dot lights truthfully (the user really is in the right tab). Same structure as the chosen option (a detour inside an existing tab) but hosted in the wrong tab: this lookup starts from the center, so jumping to the right tab to show it is out of place, Back has no clear destination (center, where the user came from, or the Lite read, which they never visited), the reading frame is cramped for a web page, and the Lite read's top/bottom bars (play, speed) do not fit a lookup. Not chosen for lookup from the center. **But it is the right shape for lookup WHILE READING** — reading in Lite, tapping a word shows the dictionary in place of the reading frame, Back returns to the reading position. That case is future work, not this plan.

### 4.4. Open-mode picker — in the Dictionary tab in Settings, next to where links are edited

**One global picker for all links, not per-link.** In the Dictionary tab of Settings, right above the "Dictionary Links" list (mac: add an "Open links" section in `DictionarySettingsView`, next to the "Show links as:" picker; Windows: a similar ComboBox in `DictionaryPage`, next to `DisplayModeCombo`):
- Options: **"In app" (WebView)** / **"In browser" (external browser)**. New default: **In app** (matches this plan's seamless goal; users who prefer the old way flip it to In browser once).
- Why global, not per-link: how links open is an app-usage habit, not a property of each dictionary — the user sets it once and forgets it; per-link would need a picker on every link row + an extra stored field, complicating the UI for something almost nobody changes per dictionary. (Open once in the external browser — long-press/right-click on a link — is a later idea, not v1.)
- Stored with the links (mac `Defaults`, Windows `AppSettings`), one new key, e.g. `dictionaryOpenMode`. The panel re-reads it on every open, so a Settings change applies immediately with no relaunch (same pattern as the links).

### 4.5. Order + difficulty (estimate)

| Step | Work | Difficulty |
|---|---|---|
| 1 | mac: WebView (WKWebView) replacing the center tab's content + Back button + restore translation state + session ends on exit + "Open links" picker in Settings | Low–medium (WKWebView is built in; the work is the content swap + Back + setting) |
| 2 | Windows: WebView2 the same way + check WebView2 Runtime, fall back to the external browser when missing | Low–medium (adds the runtime check + fallback) |
| 3 | Optional: lookup history (learn from Lookup 15 / All-in-One 20), switch dictionary provider inside the WebView without going Back | Small, after steps 1–2 work well |

**Order:** mac first, Windows follows (as always). This is a new feature, queued after the current post-reset work, only when Manh says so. It does not touch the translation/provider logic — one separate dictionary module (§4.8) + one setting.

### 4.6. Other notes

- **Separate extension later (Manh plans to build one):** out of scope for this plan. The two extensions in §1 are reference material for it: All-in-One is the fuller model (popup + floating icon + right-click menu + hotkey + Options), Lookup is the minimal model (popup + right-click menu + history). Decide later, not in the same round as the in-panel WebView.
- **Lite:** this plan is about the translation panel (center tab). Opening the dictionary from a Lite read surface follows the same pattern later (WebView, not the external browser) — not in v1.
- **Not verified:** whether the WebView2 Runtime is present on Manh's exact Windows machine (check at step 2); whether Cambridge blocks anything inside WKWebView/WebView2 (loads the page as-is, no scraping — low risk, but not run-tested yet).

### 4.7. Planned build plan — what will be done, in order

This is the plan for when Manh says to build it. Nothing here is started; each step is gated by the one before it.

**Gate 0 — WebView stability test (spike, mac first).** Before any of the planned spec becomes real architecture, prove the embedded WebView works: load each of the 5 default dictionary pages (Oxford, Cambridge, Google, YouGlish, Cambridge Vi) in a WKWebView inside the panel at 420×450 and at 600×800; check the page renders, scrolls inside the panel, in-page links/search work, and the panel's auto-hide does not fight the lookup. Pass = all 5 load and read normally. Fail = stay with the external browser and revisit — the planned spec stays a plan. This is the same bar as the Android WebView test Manh approved.

**Step 1 — mac (WKWebView).** Separate dictionary module (§4.8) + center-tab content swap + app-drawn Back button + session rules (§4.3) + "Open links" picker in Settings (§4.4). Verify by hand: tap a link → the dictionary fills the center and the center dot stays lit; Back walks web history, X → the translation is restored exactly; horizontal swipe over the page does not switch tabs, swipe over title/header does; hide the panel → the session ends and the center is back to normal; flip the picker in Settings → the next lookup follows the new mode with no relaunch; the dictionary row stays a no-swipe zone; all 5 default links plus custom links still work.

**Step 2 — Windows (WebView2).** The same behaviour as step 1, plus: check the WebView2 Runtime is present; if missing, fall back to the external browser and tell the user why. Verify on Manh's Windows machine with the same checklist as step 1.

**Step 3 — optional, only after steps 1–2 work well.** Lookup history (15–20 words, learn from the extensions in §1) and switching dictionary provider inside the WebView without going Back.

**Done means:** mac and Windows both open dictionary links in-app by default, Back walks web history, X restores the translation, the session ends on X/panel hide, the picker works, and the planned spec in §4.3 is re-labelled confirmed architecture + UX in this doc. **Out of scope for this plan:** dictionary from a Lite read surface (same pattern, later), the separate dictionary extension (§4.6), native rendering, per-link open mode, and lookup history unless step 3 is approved.

**Order:** mac first, Windows follows; after the current post-reset work; only when Manh says so. It does not touch translation/provider logic — one separate dictionary module (§4.8) + one setting.

### 4.8. Module boundary — separate dictionary module, light connection (Manh, 2026-12-21)

**Decision (spec): the in-app dictionary is a separate module with a light
connection into the panel.** It must not be integrated deeply into the main
panel/translation code, so later changes to either side stay easy. On mac the
module uses `WKWebView`; the same principle applies on Windows with WebView2
(shared principle only — each platform keeps its native implementation).

- **Own folder/module:** all dictionary code lives in its own folder
  (e.g. `Sources/Dictionary/` on mac): the web view, navigation handling,
  loading/error states, the Back button, and lookup history if step 3 is
  approved. Nothing dictionary-specific is spread through panel or
  translation files.
- **Light connection contract:** the panel passes in only the lookup word
  (and the chosen dictionary link/URL) and presents/dismisses the dictionary
  surface. The module reports back only "user went Back / session ended".
  The panel does not reach into web-view state, navigation, or history; the
  module does not reach into translation state, providers, or panel tabs.
- **Module owns its behaviour:** web-view lifecycle (created lazily on first
  open, reused across lookups within a session), navigation rules, in-page
  links/search, and error/retry states are the module's business. Changing
  dictionary sources, page handling, or history later touches the module
  only.
- **Back button (UX):** app-drawn, top-left of the dictionary area (§4.3),
  drawn and handled by the module; tapping it walks one step in web
  history, disabled on the first page. X ends the session and the panel
  restores the translation exactly as it was.
- **Temporary session (UX):** the lookup session dies on X or
  the panel hiding (§4.3); horizontal tab swipe is locked only over page content. The dictionary
  temporarily replaces the center tab's content; it never takes a panel slot
  permanently, adds no tab and no dot.
- **Open-mode picker stays as spec'd (§4.4):** one global "In app" /
  "In browser" picker in Settings; "In browser" bypasses the module and
  opens the external browser as today.

Status: planned, not built. This section records the architecture principle
only; implementation starts only when Manh says so, gate 0 first (§4.7).

---

### 4.9. Third open mode: In popup browser — the default (Manh, 2026-12-21)

**Decision (spec + UX):** the open-mode picker (§4.4) gains a third mode,
and it is the default. Modes, in picker order:

1. **In popup browser (default)** — a small floating frame beside the
   panel, like the Cambridge dictionary extension popup (§1):
   **500×610 on first open**, minimum 360×420, resizable by dragging
   edges, and the dragged size is remembered across sessions (clamped
   to the minimum and the screen). Size source numbers (§1): the
   Lookup extension uses 1/3 of the window width × 83% of its height;
   the All-in-One extension uses a fixed, user-configurable 500×610;
   TransPeek's own panel default 440×450 is too short for a dictionary
   page. Chosen (Manh 2026-12-21): All-in-One's 500×610 exactly.
   Anchored to
   the panel's side (flips left/right to stay on screen, top aligned
   with the panel). WKWebView inside, app-drawn Back top-left, close
   button; Esc or the close button ends the temporary session. Back walks web history.
   **Clicking outside keeps the popup open this round** so the lookup
   is not lost — keep-vs-close on outside click is an **open decision
   to discuss later, not settled** (Manh 2026-12-21): option A keep
   open (current temporary behaviour), option B close on outside
   click like a popover. No setting for it yet. The
   translation panel stays untouched underneath.
2. **In app** — WKWebView temporarily replaces the center tab content
   (§4.3), Back returns to the translation.
3. **In browser** — external default browser, the old behaviour.

The chosen mode applies to **every** dictionary link in the action bar
— all five defaults and any custom/user link alike, not only Cambridge
(Manh 2026-12-21); no link hardcodes its own presentation.

**Open-mode selector in the panel (spec + UX, Manh 2026-12-23, via
Windows):** a selector button sits at the **end of the favicon row**,
always next to the last favicon, inside the same horizontal scroll —
it scrolls with the row rather than staying pinned. The row's native
scroll indicator stays **visible** to show the row scrolls (Manh
2026-12-23; not hidden). Hover tooltip names the current
mode ("Open links: …"); click opens a native menu listing **In popup
browser / In app / In browser** in Settings order with a checkmark on
the remembered mode. The button icon is the current mode's standard
SF Symbol. The panel button is a **shortcut to the Settings picker**:
both read/write the one shared remembered setting
(`transpeek_dictionaryOpenMode`), so panel and Settings always match;
changing either applies to the next lookup of every link. No separate
setting, no per-link mode. The selector popover is a separate window,
so its clicks must count as inside the panel even when the panel is not
pinned (#557 feedback) — same popover-window tracking as the language
picker. In app, the dictionary page starts directly below the
TransPeek title; slogan and hint are covered while the session is open
and return on Back/X (#557 feedback, Windows parity). Horizontal
trackpad swipe is locked only over the in-app dictionary page:
swipes there belong to the page; title/header rows still switch tabs.
The Mac WKWebView uses a mobile Safari user agent so Google and other
sites serve responsive narrow-panel layouts instead of desktop pages
(#560 feedback); website data persists in a dedicated dictionary store so
captcha/sign-in cookies survive; the header settings menu switches mobile (default)/desktop identity and clears
cookies, sign-in, cache and site storage after confirmation.

**Settings Dictionary favicons (Manh 2026-12-27):** each row in
Settings → Dictionary → Dictionary Links shows the same 16 pt favicon
on the left of the link name/URL as the panel dictionary bar. Both
surfaces use the shared `DictionaryLinkIconView` and `FaviconService`
cache, with the same fallback order: site favicon, SF Symbol, then
first-letter tile. Adding or editing a link therefore needs no separate
icon data or cache.

All three presentations belong to the same separate dictionary module
(§4.8, `Sources/Dictionary/`); the panel only passes word + chosen link
and, for In app, presents/dismisses. The chosen mode is remembered
(`transpeek_dictionaryOpenMode`, default `popupBrowser`). Sessions are
temporary in every mode: non-persistent web data store, nothing kept on
disk, session dies on close/Esc (popup) or X/panel hide
   (in app); in-app horizontal tab swipe is locked only over page content. Outside click does not end the popup session this
   round (open decision above).

**Live-test checklist (branch build):** popup opens 500×610 by default
beside the panel, and a dragged size is remembered next open; each of the five default pages (Oxford, Cambridge,
Google, YouGlish, Cambridge Vi) loads and scrolls; Back walks web history, X closes popup / returns to translation in app; Esc closes the popup; clicking
outside keeps the popup open (temporary, open decision);
switching modes in Settings is remembered and applies to the next
lookup; selector at the end of the favicon row scrolls with the row,
hover names the current mode, menu checkmark matches Settings, and
changing it there syncs Settings; Settings Dictionary rows show the
shared favicon left of every default/custom link; In browser opens externally; panel translation state intact
after every exit.

## 5. Quick panel — instantly translate inside the dictionary (built on branch, Manh 2026-12-22)

Status: **built 2026-12-22 on branch `feature/dictionary-wkwebview`**
(Manh approved same-branch, no new branch, same CI round as the
dictionary #512 fix), not merged, awaiting Manh live test. Module
`Sources/QuickPanel/`; selection reported from the dictionary WKWebView
via a `selectionchange` script message; translation uses the first
enabled source in main-panel order; body max-height 240 with internal
scroll. Spec + UX below is the built behaviour.

### 5.1. What it is (spec)

- Selecting text inside the dictionary — in **In popup browser** mode and in
  **In app** mode — shows a small **Quick panel** that instantly translates
  the selected sentence, so the reader gets the meaning in context without
  leaving the dictionary page.
- **Select only, no hover yet.** Hover-to-translate inside the dictionary is
  explicitly out of the first round.
- The Quick panel is a **separate reusable component module** with a light
  connection from the dictionary WKWebView selection: the dictionary module
  passes the selected text (and its on-screen rectangle) out; the Quick
  panel owns presentation, translation request, and dismissal. Neither side
  reaches into the other's state (same boundary principle as §4.8).
- Long term the Quick panel may replace the main panel, with a Settings
  **panel style** choice defaulting to the full panel. **Deferred (Manh
  correction, 2026-12-22): temporarily there is NO switch button from the
  Quick panel to the full panel**, because the hide/show logic of the two
  panels plus the dictionary WebView is not yet thought through. The
  panel-style / switch idea stays recorded as deferred only; the Quick
  panel for now is one-source instant translate in place, closed by
  clicking outside, Esc, or deselecting the text.

### 5.2. One translation source only (spec)

- The Quick panel shows **exactly one translation source**: the **first
  enabled source in the main panel** (usually Google).
- There is **no separate Quick-panel source setting**. Reordering sources in
  the main panel automatically changes which source the Quick panel uses.
- Other sources are simply not available inside the Quick panel for now;
  the switch-to-full-panel path is deferred (see §5.1).

### 5.3. Size and look (UX) — measured ENVI blue hover panel (corrected 2026-12-22)

**Correction (Manh, 2026-12-22): ENVI has TWO floating panels, and the
model is the blue one.** The 450 px white in-page selection popup measured
earlier the same day is the wrong reference and is **not** copied.

- **Blue hover panel — the model.** Toolbar toggle "dịch nhanh khi di
  chuột — di chuột đến văn bản để dịch" (quick translate on hover). Hovering
  text shows a small light-blue tooltip with only the translated text.
- **White selection panel — explicitly NOT the model.** Toolbar toggle
  "tra cứu khi bôi đen" (look up on selection): select text, an ENVI icon
  appears, clicking it opens the white dictionary panel (450 px max,
  measured earlier; recorded here only to prevent confusing the two).

Measured 2026-12-22 from the extension package itself (Từ điển Anh Việt
ENVI, ID `cflakfhockilljdbofnanaijpmpmfcol`, package manifest version
2.0.0; store listing showed 1.1.7), text inspection only, code not run.
The blue panel is a Bootstrap tooltip (`#mttContainer` /
`.bootstrapiso .tooltip-inner` in `contentScript.js`, base styles in
`bootstrapcustom.min.css`), driven by user settings with these defaults:

- `tooltipWidth: "200"` → **max-width 200 px** (width auto, grows to fit
  short text, wraps at 200).
- `tooltipFontSize: "14"` → **font 14 px**, line-height 1.5 (Bootstrap
  `.tooltip`), text centred (`tooltipTextAlign: "center"`).
- `tooltipBackgroundColor: "#e6f9ff"` → **light blue background
  `#e6f9ff`**; `tooltipFontColor: "#000"` → black text.
- `tooltipBackgroundBlur: "15"` → `backdrop-filter: blur(15px)`.
- Padding `.25rem .5rem` (**4 px vertical, 8 px horizontal**, Bootstrap
  `.tooltip-inner`, not overridden).
- Border radius `.25rem` (**4 px**). No shadow, no border.
- **Chat-bubble arrow (Manh, 2026-12-22 — learn this detail):** a small
  arrow on the **bottom edge, centred**, pointing **down** at the
  cursor/text, so the panel reads as a chat bubble speaking from the
  selection. Measured arrow colour **`#b3ecff`**, size `.8rem × .4rem`
  (12.8 × 6.4 px), with the **6.4 px** (`.4rem`) vertical gap reserved
  for it under `placement: "top"`.
- Placement: `placement: "top"` — the panel sits **above the cursor**,
  centred on it, following the mouse (`transform: translate(clientX,
  clientY)` on mousemove), with the Bootstrap tooltip margin of 10 px.
  `pointer-events: none` — it is display-only, nothing in it is clickable.
- Height: no max-height; auto by content (long text makes a tall narrow
  panel). Content is the translated text only — no source text, no
  buttons, no links.
- Activation in ENVI: hover (`translateWhen` includes `"mouseover"`,
  sentence detection at the caret, 700 ms poll). The same tooltip also
  serves ENVI's select mode; the white panel is a separate surface.

Adopted for the TransPeek Quick panel (size/design from the blue panel;
activation unchanged for now):

- **Activation stays select-text** inside the dictionary (In popup browser
  / In app), per §5.1 — no hover activation yet, even though the design
  model is ENVI's hover panel. Hover activation is a later decision.
- **Max-width 200, height auto** (scroll inside past a screen-safe cap to
  set at implementation), **light blue `#e6f9ff` background, black 14 px
  centred text, line-height 1.5, padding 4×8, radius 4, backdrop blur**,
  anchored at the selection (above it like ENVI, flipping below near the
  top edge), clamped to the screen edge.
- **Arrow, TransPeek adaptation (spec + UX):** keep ENVI's chat-bubble
  arrow. Default position above the selection: arrow on the **bottom
  edge pointing down** toward the selection, across the same ~6.4 px gap.
  When the panel **flips below** the selection (no room above), the arrow
  moves to the **top edge pointing up** at the selection — it always
  points at the selected text, never away from it. Horizontally the
  arrow **tracks the selection centre**, clamped to stay within the
  panel width (inside the rounded corners) when edge clamping shifts the
  panel sideways, so it still aims as close to the selection centre as
  the panel allows instead of sitting fixed at panel centre. Arrow
  colour matches the panel edge/background blend — ENVI's `#b3ecff`
  against the `#e6f9ff` body, blended the same way if the body uses
  backdrop blur/translucency — so arrow and body read as one bubble,
  with no separate border or shadow mismatch.
- **Content (Manh correction, 2026-12-22): translated target text
  only, exactly like ENVI's blue panel.** No source-text line, no
  speaker / copy / close buttons row, and no dictionary-links row
  ("tra tiếp") — the reader is already inside the dictionary looking
  up the source language; the Quick panel's one job is showing the
  translated meaning of the selected sentence in context. Nothing
  else is shown or clickable inside it in this frame.

### 5.3.1. Flexible sizing — how the blue panel resizes with content

Manh asked (2026-12-22) to learn the blue panel's flexible sizing, not
just its fixed numbers. Mechanism measured from the same package
(`contentScript.js` tooltip style + `bootstrapcustom.min.css`):

**ENVI, as measured:**

- **Width shrinks to fit, capped.** `.tooltip { width: auto }` and
  `.tooltip-inner { max-width: 200px }` (the `tooltipWidth` setting,
  user-selectable 100–1000 in steps of 100, default 200). No min-width.
  Short translation → narrow panel exactly text width + 16 px padding;
  longer text wraps at 200 and the panel stops growing sideways.
- **Height is purely line-driven.** No height, no max-height, no scroll:
  height = lines × 21 px (14 px font × line-height 1.5) + 8 px vertical
  padding. A long translation makes a tall narrow panel; since
  `pointer-events: none`, there is nothing to scroll with anyway.
- **Wrap:** normal word wrap, centred text. No `overflow-wrap` /
  `word-break` is set, so one very long unbroken word can overflow the
  200 cap rather than break.
- **Position and flip:** the container is fixed, 1000 px wide with
  `margin-left: -500px`, moved to the cursor by
  `transform: translate(clientX, clientY)` on every mousemove, so the
  panel is centred on the cursor and follows it. Bootstrap/Popper
  `placement: "top"` puts it above the cursor with `.4rem` (6.4 px)
  vertical padding reserved for the arrow (`.8rem × .4rem`); Popper flip
  moves it below when there is no room above, and prevent-overflow
  (padding 5, boundary = scroll parent) shifts it sideways at edges.
- **Animation:** Bootstrap fade only — `transition: opacity .15s linear`.
  Size changes are instant (no width/height transition); each new hover
  result re-measures and the panel jumps straight to the new size,
  repositioning instantly with the mouse.

**TransPeek application (learn the mechanism, adapt where ours differs):**

- Same shrink-to-fit width: panel width = content width up to the
  **200 max**, so a one-word result is a small pill and a sentence wraps
  at 200 — never a fixed 200 box with empty space. No min-width: with
  translated text as the only content (§5.4) there is no button or
  links row to set one, same as ENVI.
- Same line-driven height (lines × line-height + padding), **but with a
  max-height cap and internal scroll** — a deliberate difference from
  ENVI, because a selected dictionary sentence can be long and ENVI's
  unbounded tall panel is not copied. Cap value set at implementation
  against the dictionary surface height.
- Wrap words normally, centred like ENVI; add long-word breaking so a
  URL or compound word cannot overflow the cap (ENVI gap, not copied).
- Anchor above the selection like ENVI, flip below near the top edge,
  shift sideways at screen edges (Popper-equivalent clamping); ours
  anchors to the selection rectangle, not following the mouse, since
  activation is select-text (§5.1).
- Fade in/out ~0.15 s like ENVI; size change between results may animate
  briefly or jump instantly — decide at implementation, ENVI jumps.

### 5.4. Layout and behaviour (UX)

- Anchored at the selection inside the dictionary surface, above it like
  ENVI's blue panel (§5.3), flipping below near the top edge and clamped
  to stay on screen. The chat-bubble arrow (§5.3) points down at the
  selection from the bottom edge, flips to the top edge pointing up when
  the panel flips below, and tracks the selection centre clamped within
  the panel width.
- Content is the **translated target text only** (Manh correction,
  2026-12-22): no source-text line, no speaker / copy / close buttons,
  no dictionary-links row, no open-full-panel button (deferred, §5.1).
  The blue panel shows the meaning and nothing else, like ENVI.
- The translation **scrolls** when long; height is auto (§5.3) up to a
  screen-safe cap set at implementation, the panel does not grow without
  bound.
- Dismissal: **Esc**, clicking **outside**, or **deselecting** the text
  hides the Quick panel.
- First round deliberately has **no long Read** and **no editing the source
  text** inside the Quick panel; both belong to the full panel.
- Deferred, not in this frame: switch button to the full panel and the
  panel-style setting, pending hide/show logic for the two panels plus the
  dictionary WebView.

### 5.5. Open points before code

- ~~Measured ENVI size~~ — done, corrected 2026-12-22 (§5.3: model is the
  blue hover panel, max-width 200, `#e6f9ff`, 14 px centred; the white
  450 px selection panel is explicitly not the model).
- ~~Buttons / links row or ENVI-exact~~ — resolved by Manh 2026-12-22:
  translated target text only, no speaker / copy / close row and no
  dictionary-links row (§5.3, §5.4).
- ~~Manh approval~~ — approved 2026-12-22, built same branch as dictionary (above).

---

## Appendix: evidence quoted (for re-checking)

| Claim | Source |
|---|---|
| File 1 is a Chrome extension, not an APK | Magic bytes `Cr24` + `manifest.json` in Drive file `1TjR0RbNq7ie41BO14ejqhM5s7P9tBgOf` (45,096 bytes, CRX v3) |
| File 2 is a Chrome extension, not an APK | Magic bytes `Cr24` + `manifest.json` in Drive file `17zVSiHnRMeCdQHfTEi3apV9K0B43TL3j` (36,627 bytes, CRX v3) |
| Lookup: popup 83% of window height (`availHeight/1.2`), 1/3 width, docked right | `popup.js` + `eventPage.js` — `height: Math.round(screen.availHeight / 1.2)` |
| Lookup: one popup, closes old before opening new; URL `/search/english/direct/?q=` | `eventPage.js` (`last_popup_tabId`), `popup.js` (`showPopup`) |
| Lookup: history of 15 words, `chrome.storage.sync`; right-click menu "Cambridge Lookup" | `popup.js` (`WORD_LIST_MAX = 15`), `eventPage.js` (`contextMenus`) |
| All-in-One: popup 500×610 default, configurable 300–1000 in Options, centered on the primary display | `background.js` (`popupWidth: 500, popupHeight: 610`), `options.html` |
| All-in-One: 26 dictionaries in the menu (including english-vietnamese); URL `/dictionary/<dict>/<word>` | `index.html` (menu), `background.js` (`lookupCambridge`) |
| All-in-One: 26px floating icon on selection, hotkey Ctrl+Shift+X, auto-close on blur (on by default) | `content.js`, `manifest.json` (`commands`), `background.js` (`autoCloseOnBlur: true`) |
| All-in-One: history of 20 words, `chrome.storage.local` | `index.js` + `background.js` (`cambridge-history`, `.slice(0, 20)`) |
| TransPeek today opens dictionary links in the external browser | mac `DictionaryBarView.swift` (`NSWorkspace.shared.open`), Windows `DictionaryBar.xaml.cs` (`Launcher.LaunchUriAsync`) |
| ENVI in-page selection popup: maxWidth 450px, narrow (<450) left 15 / width viewport−30, else left = mouse pageX clamped to 10px right margin (viewport−460), top = pageY+25, mobile icon top+17/left−12 and 360px height clamp assumption, no CSS max-height (content height + internal scroll), accent `#0d6efd` on white; tooltip radius 7–9px, .9rem/14px, line-height 1.45, padding .55–.65rem .8–.85rem | Public popup script `https://envi.jpdictionary.com/popup/envidictionary.js`, measured 2026-12-22; same popup engine injected by extension Từ điển Anh Việt ENVI v1.1.7 (ID `cflakfhockilljdbofnanaijpmpmfcol`). Toolbar popup (enable/disable + instructions) size not measured |
| TransPeek has no setting for how links open | mac `DictionarySettingsView.swift`, Windows `DictionaryPage.xaml.cs` (only the Display picker + link editing) |

### Not verified (stated plainly so it is not mistaken for a conclusion)

- WebView2 Runtime presence on Manh's Windows machine.
- Whether Cambridge blocks anything inside WKWebView/WebView2.
- Lookup's `getCurrent()` ambiguity (browser window vs the popup itself) for its 83% height ratio.


Panel height note (2027-01-01): Mac panel measured 420x450; default height raised to 500 (520/540 may follow) so In app WebView has room. Alternative kept for later: keep translation panel default and auto-expand to 540 only while In app is open, restoring previous size on close. Gear menu shows a checkmark on the selected Mobile/Desktop identity; popup browser gear also offers Reset frame size (500x610), panel/Lite does not.
