# Screen Capture + Fullscreen Translation — Research Report

- Date: 2026-12-09
- Sources: ctdoshot repo (`TIPC1110/ctdoshot`, HEAD `db8dbdd7`, read 09/12/2026); Apple Developer Documentation — ScreenCaptureKit framework page (read 09/12/2026); Apple Support, "Take screenshots or screen recordings on Mac" (read 09/12/2026); the `screencapture` man page (ss64/leancrew mirrors + a hands-on test on macOS 27.0.1, 2026); TransPeek mac code on main (08/12/2026): `Sources/Core/OCR/ScreenCaptureOCR.swift`, `Sources/Core/Permissions/PermissionManager.swift`.
- §7 sources: Apple Developer Documentation (`VNRecognizedText`, "Recognizing Text in Images"); Google Research blog 2019 via VR/AR Wiki (`vrarwiki.com/wiki/Google_Lens`); ripperhe/Bob, tisfeng/Easydict, pot-app/pot-desktop, scoltzero/TranScreen, scrtrans.hopeesolutions.com, transparent.vision, ciddwd/overlay-translator, aidanpark/screen-translator (see §7.4 + Appendix); TransPeek mac code on main (09/12/2026): `Sources/Core/OCR/IOcrProvider.swift`, `VisionOCRProvider.swift`, `TesseractOCRProvider.swift`, `Sources/Services/Providers/GoogleTranslateProvider.swift`, `Sources/UI/ReadingIndicator/ReadingIndicatorOverlay.swift`.
- Status: planned, no build decision by Manh yet. This is now a JOINT doc: §§1–6 cover system screenshot trigger + scrolling capture; §7 covers the Fullscreen Translator (Google Lens-style, added 09/12/2026). Mac first, Windows follows. Entry point decided by Manh 09/12/2026: menubar → submenu — one click for fullscreen translate (see §5 and §7.5). New feature, after the current post-reset work, only when Manh says so.
- Headline: **There is no public API to invoke the system screenshot UI (crosshair / Cmd+Shift+5 toolbar) — the closest native equivalents are the `screencapture -i -U` CLI (which shows the system's own crosshair + toolbar) and ScreenCaptureKit's `SCContentSharingPicker` (the system picker for choosing a display/app/window).** TransPeek already uses the CLI for region capture; the plan is ScreenCaptureKit in-app for window/screenshot, SCStream + AVAssetWriter for video, and ctdoshot's scroll-and-stitch loop (MIT-licensed, copyable) for scrolling capture. No new permissions are needed — Screen Recording + Accessibility are already required. **Fullscreen Translator (§7): YES, it is feasible — one click from the menubar submenu captures the whole screen, OCRs it with word boxes, translates per paragraph, and draws the translation over the original text at the exact positions on a transparent click-through overlay (the overlay-window pattern TransPeek already has). The hard parts are text fitting (translated text is longer/shorter than the original) and the overlay going stale when the screen changes — both handled in v1 by auto-shrink-to-fit and dismiss-on-change, not by live re-translation.**

## 1. ctdoshot — what it is and how it works

### 1.1. Facts

| Item | Value |
|---|---|
| Repo | https://github.com/TIPC1110/ctdoshot (HEAD `db8dbdd7`, read 09/12/2026) |
| What | Menu-bar screenshot tool for macOS: capture, annotate, copy/save |
| Language / framework | Swift 5.9, Swift Package Manager, macOS 13+ |
| Bundle ID | `com.ctdoshot.app`, menu-bar app (`LSUIElement`) |
| License | MIT © ctdoteam — copyable with attribution (keep the copyright notice in copies) |
| Capture modes | Region, fullscreen, active window, last region, scrolling stitch |
| Hotkeys | Carbon `RegisterEventHotKey`, rebindable in Preferences (region ⇧⌘S, screen ⇧⌘3, window ⇧⌘W, last region ⇧⌘L, scrolling ⌥⇧⌘X, OCR quick ⌃⌥⌘O, history ⇧⌘H) |
| Editor | Arrow, text, steps, rect, freehand, crop, pixelate blur, undo/redo |
| OCR | Vision `VNRecognizeTextRequest` (EN / VI / JP), history search by OCR |

### 1.2. Capture engine — ScreenCaptureKit in-process, no CLI

`Sources/ctdoshotCore/CaptureEngine.swift` (20 KB):

- Permission check via `CGPreflightScreenCaptureAccess()` / `CGRequestScreenCaptureAccess()`; help alert opens System Settings via `x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`.
- One-shot stills: `SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)` → pick the display by the region's center point → `SCContentFilter(display:excludingWindows:)` → `SCStreamConfiguration` (sourceRect = crop, width/height = crop × backing scale, `scalesToFit = false`, `showsCursor = false`, pixel format `kCVPixelFormatType_32BGRA`) → `SCScreenshotManager.captureImage(contentFilter:configuration:)` on macOS 14+, fallback to a one-frame `SCStream` (`captureViaStream`) on macOS 13.
- Region selection: a custom `RegionSelectionOverlay` (drag to select); the last region is persisted (`LastRegionStore`).
- Window capture (`captureFrontmostWindow`): finds the frontmost app via `NSWorkspace.shared.frontmostApplication` (skips its own PID/bundle and system owners: Window Server, Dock, Control Center, Notification Center, SystemUIServer, Spotlight), picks that app's largest on-screen window (≥50×50), captures it with `SCContentFilter(desktopIndependentWindow:)`. Note: it captures the frontmost app's LARGEST window, not a user-picked window — there is no click-a-window picker.
- Signing lesson (README): ad-hoc signing (`codesign -s -`) changes the binary hash on every build, so macOS treats each build as a new app and re-prompts for Screen Recording. A named signing cert (`ensure-signing-identity.sh` + `package-app.sh`) keeps the TCC grant stable. Same lesson as TransPeek's unsigned-build TCC fragility (see §2.6).

### 1.3. Scrolling capture in detail

Two files: `Sources/ctdoshotCore/CaptureEngine.swift` (`performScrollingCapture`, `postScrollWheel`) + `Sources/ctdoshotCore/ScrollStitcher.swift` (6 KB). The mechanism:

1. The user drags a region (same overlay as region capture). The region is the visible viewport to scroll.
2. Capture the first frame of the region with ScreenCaptureKit.
3. Loop (up to `maxScrollFrames = 15`, total stitched height capped at 20,000 points, user-settable via the `scrollMaxHeight` default `"20000"`):
   a. Post a synthetic scroll-wheel event at the region's center: `CGEvent(scrollWheelEvent2Source:units:.line, wheelCount:1, wheel1: -3, ...)` posted to `.cghidEventTap` — injected at the HID level, so the app under the cursor scrolls as if the user scrolled. This needs the Accessibility permission to post events (see §2.6).
   b. Wait 250 ms for the content to settle.
   c. Capture the region again.
   d. Stop if the new frame is pixel-identical to the previous one (`imagesLikelyEqual` compares TIFF data) — that means the end of the scrollable area.
   e. Otherwise append the frame; progress estimate adds half a frame height per step.
4. Stitch all frames with `ScrollStitcher.stitch(frames:minOverlap:10, maxOverlap: min(120, regionHeight/2))`.
5. If stitching fails, return the last frame and flag it as partial (`isPartial = true`, shown as a toast).

`ScrollStitcher` is a pure image-stitching utility — it does NOT scroll anything itself:

- For each pair of consecutive frames, it finds the best vertical overlap by trying every overlap from `minOverlap` to `maxOverlap` and picking the one with the lowest grayscale row mean-squared error (MSE) between the bottom band of the first image and the top band of the next.
- It then composites the two images in a `CGContext` (top-left coordinates), placing the next image so its top `bestOverlap` rows land on the canvas's bottom band. New height = h1 + h2 − bestOverlap.
- Grayscale conversion is done by drawing into a `CGColorSpaceCreateDeviceGray` context; the width used is the min of the two frames' widths.

Honest limits (from the repo itself): the README roadmap lists "Richer scrolling stitch reliability" as still planned — i.e. the current stitch works for clean vertical scrolling (web pages, documents) but is not yet reliable everywhere. Failure modes the code does not handle: sticky headers (duplicated in every frame), lazy-loaded content (blank bands), horizontal scroll, scroll momentum/overshoot, apps that ignore synthetic wheel events, and content that changes between frames (animations, video, clocks).

### 1.4. Video recording

`Sources/ctdoshotCore/ScreenRecorder.swift` (849 lines): `SCStream` (screen frames) + `AVAssetWriter` (MP4, H.264) + microphone via `AVCaptureAudioDataOutputSampleBufferDelegate`, with pause/resume, a synthetic-audio session fallback, and elapsed-time tracking. `GIFConverter.swift` converts a recording to GIF. Caveat: the README roadmap still lists "Video / GIF recording" as planned, so the recording code exists but is plausibly partial/polish-pending — treat it as a working pattern to copy, not a finished feature to lift verbatim.

### 1.5. What TransPeek can learn / copy vs what does not apply

| Learn / copy | Why |
|---|---|
| ScreenCaptureKit one-shot pattern (`SCShareableContent` → `SCContentFilter` → `SCStreamConfiguration` → `SCScreenshotManager.captureImage`, SCStream fallback) | The native replacement for the `screencapture` CLI; same permission, no subprocess, returns a `CGImage` directly (no temp file). MIT license allows copying with attribution. |
| Scrolling capture loop (synthetic wheel event + 250 ms settle + re-capture + stop-on-identical + MSE-overlap stitch) | The whole mechanism is ~150 lines + the stitcher; it is the only scrolling-capture recipe in the repo and it is copyable. |
| Window capture via `SCContentFilter(desktopIndependentWindow:)` + frontmost-app detection | Gives clean window shots (no shadow handling, no click-a-window UI to build). |
| Permission UX (preflight check → request → help alert with a deep link to System Settings → quit/reopen note) | TransPeek already polls permissions; ctdoshot's help-alert wording and the signing-identity lesson are directly reusable. |
| `SCContentSharingPicker` as the system window/app picker | Apple's recommended selection UI (see §2.2) — ctdoshot does not use it, but TransPeek should prefer it over building a custom window picker. |
| **Does NOT apply** | |
| The annotation editor (arrows/text/steps/blur/crop) | TransPeek is a translator, not an editor — out of scope. |
| Menu-bar-only presence | TransPeek already has a menubar icon + panel; the capture entry point is the menubar submenu (decided, §5), not a separate menu-bar app. |
| Carbon `RegisterEventHotKey` for global hotkeys | TransPeek already has its own shortcut system (`Sources/Shortcuts/`); do not import a second one. |
| OCR history search | TransPeek's OCR feeds translation, not a searchable history. |

## 2. The macOS native screenshot paths (official docs first)

### 2.1. `screencapture` CLI — the system tool, scriptable

Source: the `screencapture` man page (ships with macOS; read via the ss64/leancrew mirrors + a hands-on test on macOS 27.0.1, 2026). It captures stills AND video:

| Need | Flag |
|---|---|
| Whole screen | `screencapture file.png` (no flags) |
| Interactive region/window (system crosshair; Space toggles window mode; Esc cancels; Control = clipboard) | `-i` |
| Selection only / window only / start in window mode | `-s` / `-w` / `-W` |
| One window by ID | `-l <windowid>` |
| Rectangle | `-R x,y,w,h` |
| Clipboard instead of file | `-c` |
| No shutter sound | `-x` |
| Format / delay | `-t jpg\|png\|pdf\|tiff` / `-T <seconds>` |
| Show the interactive toolbar in interactive mode | `-U` |
| Starting style: selection / window / video | `-J selection\|window\|video` |
| Video recording | `-v` (open-ended) / `-V <seconds>` (stops by itself) |
| Audio in video / show clicks | `-g` (default input) / `-G <id>` / `-k` |
| Open result in Preview / QuickTime | `-P` |

- Still needs Screen Recording permission (the hands-on test ran "from a shell that was allowed to capture the screen").
- TransPeek already uses this CLI today (`Sources/Core/OCR/ScreenCaptureOCR.swift` runs `/usr/sbin/screencapture -i <tmpfile>` via `Process`). So the CLI path is proven inside TransPeek.

### 2.2. ScreenCaptureKit — the native in-app framework (macOS 12.3+)

Source: Apple Developer Documentation, ScreenCaptureKit framework page (read 09/12/2026).

- "Stream screen content and audio to your app with fine-grained control over what you capture." Frames arrive as `CMSampleBuffer`.
- **Apple's recommendation: "Use `SCContentSharingPicker`, the system screen-sharing control, as the recommended approach for letting people select content sources and manage active streams, rather than building your own selection UI."** The picker is the system UI for choosing a display/app/window — the closest Apple offers to a system capture UI for third-party apps.
- Permission: "Request screen recording permission from the person before capturing content. In the Info pane of the Xcode target editor, add a `NSScreenCaptureUsageDescription` key with a description of why your app requires screen recording access."
- `SCScreenshotManager` — "An instance for the capture of single frames from a stream." One-shot `captureImage(contentFilter:configuration:)` (macOS 14+) returns a `CGImage`; `captureSampleBuffer` returns a `CMSampleBuffer`. (Availability macOS 14+ per WWDC23 session 10136 "What's new in ScreenCaptureKit" + multiple guides citing Apple docs; the direct Apple doc page for the class could not be text-extracted during this research — see Appendix.)
- `SCStream` is the continuous path (video): `SCStream(filter:configuration:delegate:)` + `addStreamOutput` → frames via `SCStreamOutput`; audio via `.audio` output type / `capturesAudio` / `captureMicrophone` (macOS 15 adds microphone capture + file-based `SCRecordingOutput`).
- `SCShareableContent` lists displays, running apps, and windows; `SCContentFilter` selects one (display / `desktopIndependentWindow:` / running application); `SCStreamConfiguration` sets size, pixel format, `sourceRect` (crop), `showsCursor`, frame rate.
- TransPeek requires macOS 15.0+, so `SCScreenshotManager` needs no availability gate.

### 2.3. `CGWindowListCreateImage` — deprecated, do NOT use

- Deprecated in macOS 14.0, **obsoleted in macOS 15.0** ("Please use ScreenCaptureKit instead") — `CGWindow.h` in the macOS 27 SDK marks it `SCREEN_CAPTURE_OBSOLETE(10.5, 14.0, 15.0)`. At TransPeek's deployment target (macOS 15.0) it is a hard compile error, not just a warning. (Source: `CGWindow.h` quoted in the NoSleepLab note, 2026; corroborated by Apple WWDC23 notes: "CGWindowListCreateImage is now deprecated — migrate to this [SCScreenshotManager]".)
- Apple's macOS 15 release notes also warn that deprecated content-capture APIs can trigger privacy alerts. No reason to touch it.

### 2.4. The system shortcuts + Screenshot toolbar (what the user presses)

Source: Apple Support, "Take screenshots or screen recordings on Mac" (support.apple.com, read 09/12/2026).

| Action | Shortcut |
|---|---|
| Capture the entire screen | Shift-Command-3 |
| Capture a portion (crosshair drag) | Shift-Command-4 |
| Capture a window / menu bar | Shift-Command-4, then Space, then click |
| Open Screenshot (toolbar: entire screen / window / portion / record entire screen / record a portion / record a window on Tahoe 26+) | Shift-Command-5 (or Spotlight → Screenshot, or Applications → Utilities → Screenshot) |
| Copy to clipboard instead of saving | Hold Control with any of the above |

- The toolbar has an Options menu (save location, timer 5/10 s, floating thumbnail, pointer/clicks) and remembers settings. A completed shot shows a floating thumbnail bottom-right for a few seconds.

### 2.5. Can an app invoke the system screenshot UI programmatically? — No public API

This is the key question for Manh's "trigger directly, as if the user pressed the shortcut." The answer is **no — Apple provides no public API to open the Screenshot toolbar or show the Cmd+Shift+4 crosshair.** What exists instead:

| Approach | What it does | Verdict |
|---|---|---|
| **`screencapture -i` (CLI)** | Shows the system's own interactive crosshair (Space = window mode, Esc = cancel). The user picks; the result goes to a file or clipboard. | **Use it.** This IS the system UI, invoked programmatically. TransPeek already launches this CLI for OCR capture. |
| **`screencapture -i -U` (CLI)** | Same crosshair + the interactive toolbar (`-J selection\|window\|video` sets the starting style). | **Use it** when the user should choose the mode (still vs video) in the system UI. |
| **`SCContentSharingPicker` (ScreenCaptureKit, macOS 14+)** | Apple's system picker for choosing a display/app/window to capture — Apple's recommended selection UI, but it is a *content picker for streams*, not the screenshot toolbar. | **Use it** for window picking (instead of building a custom picker). |
| **Launch Screenshot.app via `NSWorkspace`** | Screenshot.app lives in Applications → Utilities and opens from Spotlight; launching it should show the toolbar. | Plausible workaround, **not verified**: no source read in this research confirms what happens when another app launches Screenshot.app programmatically (whether the toolbar appears, or the app just activates). Do not build on it without a spike test. |
| **Synthesize Cmd+Shift+5 via `CGEventPost`** | Posts synthetic key events to the HID tap. Needs the **Accessibility** permission (`AXIsProcessTrusted`); **App Sandbox blocks it outright** (Mac App Store builds cannot inject — `AXIsProcessTrusted()` returns false); and one documented case on macOS 26.5 (Tahoe) shows synthesized events failing to reach a hotkey matcher at all (Stream Deck daemon → Wispr Flow, nick-liu.com, 2026). | **Do not use.** Fragile, permission-heavy, and whether a synthesized Cmd+Shift+5 even triggers the system screenshot shortcut is **not verified** by any source read here. |
| **AppleScript / System Events keystroke** | Same injection idea through a different layer; same Accessibility requirement, same fragility. | **Do not use.** |

Bottom line: the "system trigger" in TransPeek should be the `screencapture` CLI (`-i` / `-i -U`) for the system UI, and ScreenCaptureKit in-app for silent captures. There is no supported way to press the user's shortcut for them.

### 2.6. Permissions — what each path needs, and how it meets TransPeek

| Path | Permission needed |
|---|---|
| `screencapture` CLI | Screen Recording (the CLI runs as a child process; the grant belongs to TransPeek) |
| ScreenCaptureKit (stills + video) | Screen Recording + `NSScreenCaptureUsageDescription` in Info.plist (new key to add) |
| Scrolling capture (synthetic wheel events) | Screen Recording (capture) + **Accessibility** (posting the scroll events via `CGEventPost`) |
| Synthesizing the system shortcut | Accessibility (and it still may not work — see §2.5) |

- **No new permissions.** TransPeek already requires Accessibility + Screen Recording: `Sources/Core/Permissions/PermissionManager.swift` (main, 08/12/2026) polls both every 1.5 s (`AXIsProcessTrusted` + `CGPreflightScreenCaptureAccess`), and `allPermissionsGranted` gates the features. So every recommended path below reuses grants the user has already made.
- Two TransPeek-specific permission realities (from `PermissionManager.swift` comments): (a) a Screen Recording / Accessibility grant made while TransPeek is running only takes effect after a relaunch (`needsRelaunch`); (b) this build is unsigned, so macOS has no stable code-signing identity to attach a grant to — a grant for a previous build can stay switched on in System Settings while binding to the old binary, so the new build still reads as denied and the stale entry must be removed and re-added by hand. ctdoshot hit the same wall and fixed it with a named signing cert (`ensure-signing-identity.sh`); TransPeek will hit the same wall for ScreenCaptureKit until it is signed. This is a known limitation, not a blocker for planning.

## 3. Where TransPeek stands today (main, 08/12/2026)

- Region capture already exists: `Sources/Core/OCR/ScreenCaptureOCR.swift` (144 lines) runs `/usr/sbin/screencapture -i <tmpfile>` via `Process`, reads the image back, deletes the temp file; `captureImageToClipboard()` uses `-i -c`; `captureAndRecognize()` OCRs the image with Vision first, Tesseract as fallback (Vision supports none of the requested languages → skip straight to Tesseract).
- No ScreenCaptureKit, no `CGWindowListCreateImage`, no video recording, no scrolling capture, no window capture.
- Trigger today: ⌥S (region capture → OCR → translate). Permissions: Accessibility + Screen Recording, polled by `PermissionManager`.

## 4. Comparison + recommendation

Native first (TransPeek's standing rule: check native before custom-building). "Native" here means ScreenCaptureKit / `screencapture` CLI — both are Apple's own tools; ctdoshot's loop is the custom part, and only for scrolling.

| Part | Options | Recommendation |
|---|---|---|
| **Window capture** | (a) `screencapture -i -w` / `-W` — system window picker, one line, already proven in TransPeek. (b) ScreenCaptureKit `SCContentFilter(desktopIndependentWindow:)` + `SCScreenshotManager.captureImage` — silent, in-app, no subprocess, no temp file. (c) `SCContentSharingPicker` — system picker UI for the user to choose the window. | **(b) as the main way, (c) as the picker, (a) as the fallback.** In-app capture keeps the image in memory straight into OCR; the system picker is Apple's recommended UI; the CLI stays as the fallback (it is already wired in). |
| **Screenshot (region / fullscreen)** | Already done via `screencapture -i` (region). Fullscreen = `screencapture` with no flags, or SCK with a display filter. | **Keep the CLI for the interactive system UI; add SCK one-shot capture for silent fullscreen/region shots** (no temp file, no subprocess round-trip). Both stay — they serve different needs (user picks vs app captures). |
| **System trigger ("as if the user pressed the shortcut")** | (a) `screencapture -i -U` — the real system crosshair + toolbar. (b) Synthesize Cmd+Shift+5 — no public API, needs Accessibility, sandbox-blocked, unverified. (c) Launch Screenshot.app — unverified. | **(a).** It is the system UI, invoked programmatically, with zero new permissions. (b) and (c) are not built on. |
| **Video recording** | (a) `screencapture -v` / `-V <seconds>` — one command, writes a .mov (H.264), audio with `-g`/`-G`, clicks with `-k`; but no start/stop control from the app (open-ended `-v` has no documented stop) and no progress UI. (b) ScreenCaptureKit `SCStream` + `AVAssetWriter` — full control (start/pause/stop, mic, file output), the pattern ctdoshot's `ScreenRecorder.swift` already implements. | **(b) as the main way** (control + in-app UX); (a) only as a cheap fallback for a fixed-length clip (`-V <seconds>`). Video is the heaviest part — it needs a recording indicator, stop control, and file handling; keep it behind the others in order. |
| **Scrolling capture** | (a) ctdoshot's loop: synthetic `CGEvent` scroll (−3 lines) + 250 ms settle + re-capture + stop-on-identical + MSE-overlap stitch (`ScrollStitcher`). MIT-licensed, ~150 lines + stitcher. (b) Web-page scrolling (scroll a `WKWebView` / use the page's own scroll height) — only works for pages TransPeek itself renders, not for other apps. (c) Accessibility scroll (ask the target app to scroll via AX) — per-app, fragile. | **(a) — copy ctdoshot's loop + stitcher.** It works on any app (it scrolls whatever is under the cursor), needs only the permissions TransPeek already has, and the license allows it. Expect v1 to work well on web pages and documents; sticky headers, lazy loading, and apps that ignore synthetic wheel events are known limits — the README itself lists stitch reliability as still planned. |

## 5. How it connects to TransPeek

- **Flow:** a captured image feeds the existing OCR → translate flow unchanged: image → `ScreenCaptureOCR.recognizeText` (Vision, Tesseract fallback) → translation panel. A captured video is different — video has no text to OCR frame-by-frame in v1; the v1 use is recording a screen region/window for the user to keep/share (and, later, frame extraction for OCR). Do not promise video-to-text in v1.
- **Trigger / entry points — DECIDED (Manh, 09/12/2026): the menubar → submenu.** The menubar menu gets a submenu holding the capture options: window capture, screenshot, video recording, scrolling capture. Not the panel, not a floating button. The submenu is the single entry point for all four capture modes; the existing ⌥S region-capture shortcut stays as the fast path for the common case (region → OCR → translate).
- **Where the capture runs:** capture code lives in a new `Sources/Core/Capture/` module (one feature = one module, per the architecture rule), next to `Sources/Core/OCR/` — it produces a `CGImage` (stills) or a file URL (video) and hands it to the existing OCR/translation flow. Do not touch the working OCR/translation code; the new module only calls into it.
- **What the user sees:** menubar → submenu → pick a mode → (for region/scrolling) drag the region with the system crosshair or TransPeek's own overlay → result goes to the panel (image → OCR → translate) or, for video, to a file + a small recording indicator while recording. Do not over-specify the UI here — the submenu contents are decided; the rest is detailed at implementation time.

## 6. Difficulty + order

| Step | Work | Difficulty |
|---|---|---|
| 1 | Window capture: ScreenCaptureKit one-shot (`SCScreenshotManager.captureImage` + `SCContentFilter(desktopIndependentWindow:)`) + `SCContentSharingPicker` for picking; `screencapture -i -w` as fallback | Low–medium (SCK is new to the codebase; the permission/relaunch quirks are the real work) |
| 2 | Screenshot: keep the CLI for interactive capture; add SCK silent fullscreen/region capture (no temp file) | Low (builds on step 1's SCK plumbing) |
| 3 | Scrolling capture: copy ctdoshot's loop + `ScrollStitcher` (MIT, attribution kept); region overlay reuse; partial-result handling | Medium (the loop is short; reliability tuning — scroll amount, settle time, sticky headers — is the real work) |
| 4 | Video recording: `SCStream` + `AVAssetWriter` (copy ctdoshot's `ScreenRecorder` pattern); start/stop + recording indicator + file output; mic optional | Medium (most code is new: stream lifecycle, file writing, stop control) |

**Order:** mac first, Windows follows (as always). Windows side, one line: Windows follows with its own native capture path (no detail in this report). This is a new feature, queued after the current post-reset work, only when Manh says so. It does not touch the translation/provider logic — one new module + one menubar submenu.

---

## 7. Fullscreen Translator — Google Lens-style, whole-screen translate

### 7.1. What Manh wants (spec, decided 09/12/2026)

- **1 click:** menubar → submenu → "Translate fullscreen" (the same submenu as the capture options, §5).
- **The whole screen is translated at once, Google Lens style on Android:** the translated text replaces the original text at the EXACT position where the original text is displayed.
- **Hide the original text with a white/gray background, then draw the translated text on top** (Manh's suggestion).
- **Question to answer:** is it feasible? Self-write, find existing tools, or dig GitHub repos? Answer below: yes, feasible, self-written on TransPeek's existing pieces — no existing tool needs to be embedded (§7.4).

### 7.2. How Google Lens does it (reference behaviour)

- **Two modes:** live camera (the overlay repaints as you move; tap the shutter to freeze the frame) and photo/still (the same overlay on a frozen image). TransPeek's v1 is the still-image model — one frozen capture, not a live repaint.
- **Pipeline** (Google Research blog 2019, summarized in VR/AR Wiki): OCR finds character-level bounding boxes, merged into lines with a Hough transform; script detection; Knowledge Graph corrects OCR errors; coherent text blocks (columns) are detected; reading order comes from alignment, language, and paragraph geometry. Neural machine translation then translates entire sentences, not single words.
- **Overlay fitting:** Lens "redistributes [the translation] into lines of similar length, picks a matching font size and matches the colors of the translation and its background to the original, using a heuristic that assumes the text and background differ in luminosity."
- **Sept 2022 (Search On): GAN-based blending** — translated text is blended into the background of the image; rolled out Feb 2023 on Android phones with 6 GB+ RAM. That is the inpainting tier: out of scope for TransPeek v1 (see §7.3e).
- Lens sends the image to Google for processing (not on-device, offline packs aside). TransPeek's OCR is on-device; only the translation text goes to Google, as today.

### 7.3. Feasibility, part by part

**Overall verdict: YES.**

| Part | Verdict | Evidence / notes |
|---|---|---|
| (a) Fullscreen capture | **YES** | Already proven in TransPeek: the `screencapture` CLI (region today; fullscreen = no flags) and the ScreenCaptureKit one-shot path planned in §4. One display at a time via SCK (`SCShareableContent` lists the displays); one overlay window per display. No new permission. |
| (b) OCR with word/line boxes | **YES, with one new piece** | Vision already runs in TransPeek (`.accurate`, `VNRecognizeTextRequest`). Each `VNRecognizedTextObservation` is one line and carries `boundingBox` (normalized coordinates) — and `VNRecognizedText.boundingBox(for: Range)` gives the box of any substring, i.e. per-word boxes (Apple Developer Documentation, `VNRecognizedText`; the accurate path tokenizes on whitespace). What is NEW: TransPeek's `OcrProvider` protocol returns only `String` — `VisionOCRProvider` discards the observations after joining the top-candidate strings. The fullscreen feature needs a new `recognizeTextWithBoxes` path that keeps the observations (line boxes + word boxes via `boundingBox(for:)`). Tesseract can also give word boxes (TSV/hOCR), but the current `TesseractSwiftClient` wrapper returns text only — same new-path work if the fallback path needs boxes. The fallback chain itself is unchanged (Vision → Tesseract). |
| (c) Translate segments + map back to boxes | **YES, with a fitting ladder** | TransPeek's Google provider already uses the free `translate.google.com/translate_a/single` endpoint and parses `json.sentences[].trans` — the response is already segmented per sentence (`Sources/Services/Providers/GoogleTranslateProvider.swift`). Design: group OCR lines into paragraphs by geometry (same column, vertical gap < ~1.2× line height, no blank line), translate per paragraph in a few batched requests — NOT one request per line (a 100-line screen would be a request storm and hit the same 429 the panel already sees) — then redistribute the translation across the paragraph's line boxes (Lens-style: lines of similar length). Fitting ladder per box: (1) shrink the font until it fits (floor ~60% of the original size); (2) wrap to 2 lines inside a box grown downward; (3) if it still does not fit, let the box grow — the opaque background rect grows with it, since the overlay can exceed the original box and just cover more of the screen. Long translations (EN→VI expands ~15–30%) are the normal case, not the exception — the ladder is the feature, not an edge case. |
| (d) The overlay | **YES — the pattern already exists in TransPeek** | `ReadingIndicatorOverlay` (`Sources/UI/ReadingIndicator/ReadingIndicatorOverlay.swift`) already draws over other apps' windows from a transparent window: borderless non-activating `NSPanel`, `isOpaque = false`, `backgroundColor = .clear`, `ignoresMouseEvents = true` (clicks pass through, the window never becomes key), `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`. The fullscreen overlay is the same window, fullscreen-sized, drawing one opaque background rect + translated text per box instead of highlight fills. Click-through stays: the user can still click and type in the app beneath. Interactive overlay (click a translated block to copy it) is a v2 option — it needs `ignoresMouseEvents = false` on hover over a block, which conflicts with click-through; v1 is view-only. **Scroll / window move / dynamic content:** the overlay is a FROZEN snapshot — when the underlying content changes, the overlay is wrong, not just misaligned. v1 handles it by dismissing, not by live re-translation: reuse the ReadingIndicator follow-timer pattern (poll the frontmost window frame every 0.3 s; if it moved or resized, dismiss), plus dismiss on Esc, on the menubar toggle, and when the frontmost app changes. Live re-translation (Transparent re-reads 10×/s) is explicitly NOT v1 — it multiplies OCR + translate calls and spends the same 429 budget the panel already watches. |
| (e) Hiding the original (white/gray background vs inpainting) | **YES — three tiers, v1 = sampled color + white/gray fallback** | (1) Flat white/gray rect (Manh's suggestion): trivial, always works, looks "patched" but is unambiguous. (2) Sampled background color: read the pixels just outside each box's border, fill with the median — looks native on the solid backgrounds most UI text sits on; cheap (a few `CGImage` reads). (3) GAN inpainting (Lens 2022): needs an ML model — out of scope. Recommendation: v1 = tier 2 with tier 1 as the fallback (sampling fails, low contrast, or photo background → white or gray, whichever contrasts better with the translated text color). The rects are opaque; only the window is transparent. |

### 7.4. Existing tools / repos — what they do, what TransPeek can reuse

| Tool | What it does (overlay vs window) | License | Reuse for TransPeek |
|---|---|---|---|
| **Bob** (ripperhe/Bob) | macOS menu-bar translator; ⌥+S screenshot translate, ⌥+D selection, ⌥+A input; 30+ services. Results go to its translation window (`TranslateViewController`); one secondary source mentions a mode that lays the translation over the screenshot itself (unverified). | **Closed source** — the GitHub repo is documentation/feedback only; Mac App Store distribution. | Nothing reusable except the UX idea (menu-bar + shortcuts), which TransPeek already has. |
| **Easydict** (tisfeng/Easydict) | macOS menu-bar translator; ⌥+S screenshot translate, Vision OCR + Youdao fallback, 20+ services side by side. Results in a window, NOT an in-place overlay. | **GPL-3.0**, ~14.2k stars, macOS 13+. | Reference only: its screenshot capture builds on the open component `Capture-Screen-For-Multi-Screens-On-Mac`; its Vision OCR path is the one TransPeek already has. Do not embed the app. |
| **Pot** (pot-app/pot-desktop) | Tauri/Rust, cross-platform; screenshot OCR + translate, multi-engine side-by-side, hotkey floating window that disappears on mouse move. | **GPL-3.0, but the repo is ARCHIVED** (read-only, Sept 2026; last release 3.0.7, 2025-05-10). | Reference only, do not build on it. Not an in-place overlay either (floating window). |
| **TranScreen** (scoltzero/TranScreen) | macOS menu-bar app, Swift 6, macOS 15+, ScreenCaptureKit + Vision + Apple Translation framework. **True in-place overlay:** region translation (⌘E) shows the translation directly as an overlay; realtime translation regions (⌘M, up to 8 persistent regions, continuously refreshed). | **GPL-3.0**; README says still evolving. | **Closest existing macOS tool to what Manh wants.** Study its overlay + region-refresh design; do not lift code verbatim — TransPeek's own overlay (`ReadingIndicatorOverlay`) already exists, so the clean route is to learn the pattern and write TransPeek's own. (GPL-3.0 code combined into TransPeek's AGPL-3.0 work is legally possible, but learning the pattern avoids the licensing question entirely.) |
| **Screen Translate** (tam-hopee/screen-translate) | Free macOS utility, macOS 13+. **Overlay Translation (⌥⇧O): translations directly on top of the original text, with 4 grouping styles — Paragraph, Diagram, Line by Line, Table** (the grouping-styles idea is directly relevant to §7.3c); zoom, resize, click to copy, Esc to close. Also Live Translate (⌥⇧L, monitor a region continuously) and Translate In-Place (⌥⇧R, Accessibility + local LLM). | **Not verified** (repo lookup returned 404 during this research). | Do not copy code until the license is checked; the grouping-styles idea itself is a UX pattern, not code. |
| **Transparent** (transparent.vision) | Commercial macOS app ($4.99 one-time, activation code), macOS 15+. "A pane of glass that translates whatever it covers": click-through, translations move with the app's text while scrolling, hover shows the original, select/copy translations like normal text. Uses macOS built-in Translation models on-device; Accessibility permission to read text under the glass; Screen Recording only for pictures/games/scans. Re-reads the app 10×/s (live, not one-shot). | **Closed source, commercial.** | Nothing reusable; it proves the LIVE model works, and it proves the alternative input path (read text via Accessibility instead of OCR) for native text. TransPeek's v1 is the one-shot (frozen) model, not live — see §7.3d. |
| **Screen Translator / overlay-translator** (ciddwd/overlay-translator, Android) | Kotlin, captures via MediaProjection/Shizuku, OCR, translates, draws back over the original text. BLOCKS mode (translated text above/below/over each region) or draggable floating window; floating-ball tap = full-screen translate. | **Apache-2.0**, actively maintained (v0.4.7, 2026-09-13). | Closest Android analog — relevant to SeeLess's OCR screen-translate plan (same pipeline, Android side). The BLOCKS-mode placement idea carries over; the mac implementation is separate (different platform). |
| **Screen Translate** (aidanpark/screen-translator, Android) | Kotlin/Compose, MediaProjection + ML Kit / PP-OCRv5, overlay rendering, floating translation overlay. | **PolyForm Noncommercial 1.0.0** — free for noncommercial use only. | **Do not copy code from it** — TransPeek has a Pro plan. Listed for completeness, not a source. |
| **Google Lens** (reference, not a repo) | See §7.2. | No public API, no code to reuse. | Behaviour reference only. |

**Bottom line: no existing desktop tool needs to be embedded.** The closest code to study is TranScreen (overlay + realtime regions, GPL-3.0) and the Screen Translate grouping styles; the build is self-written on TransPeek's own capture + OCR + translate + overlay pieces. The one thing TransPeek does NOT have and must write is the box-mapping + fitting + overlay-lifecycle code (§7.5).

### 7.5. Recommended direction (native first)

- **Entry point — DECIDED (Manh, 09/12/2026): menubar → submenu, 1 click ("Translate fullscreen"),** the same submenu as the capture options (§5). ⌥S stays the fast path for region → OCR → translate.
- **What reuses existing TransPeek code:** fullscreen capture (§4: `screencapture` CLI today, SCK one-shot planned); OCR engines (Vision + Tesseract, §3); Google Translate provider (`translate_a/single`, sentence segments already parsed); the overlay window (`ReadingIndicatorOverlay` — same window class, new content view); permissions (Screen Recording + Accessibility already required — no new permission); the menubar submenu (§5).
- **What is NEW (write it):** (1) `recognizeTextWithBoxes` — keep Vision observations (line boxes + `boundingBox(for:)` word boxes) instead of discarding them; same for Tesseract TSV if the fallback path needs boxes; (2) paragraph grouping by geometry + per-paragraph batched translation + redistribution across line boxes; (3) the fitting ladder (shrink → wrap → grow); (4) the fullscreen overlay content view (opaque background rects + translated text, one window per display) + lifecycle (dismiss on Esc / menubar toggle / frontmost-window frame change / app switch); (5) background-color sampling with white/gray fallback.
- **What is explicitly NOT v1:** live re-translation (Transparent-style 10×/s re-read); clickable/copyable translated blocks (needs hover hit-testing, conflicts with click-through); GAN inpainting; video-frame translation (video is record-only in v1, §5).
- **Difficulty + order:**

| Step | Work | Difficulty |
|---|---|---|
| 1 | `recognizeTextWithBoxes` (Vision line + word boxes; Tesseract TSV if needed) | Low–medium (the observations are already in hand; new return type + tests) |
| 2 | Fullscreen capture via SCK (one shot per display) + overlay window (reuse the ReadingIndicatorOverlay pattern, fullscreen content view) + dismiss lifecycle | Medium (the window pattern exists; fullscreen sizing + multi-display + lifecycle are new) |
| 3 | Paragraph grouping + batched per-paragraph translation + redistribution + fitting ladder + background sampling | Medium (the algorithm is the work; OCR and translation errors compound here) |
| 4 | Polish: click-to-copy on a block (v2), live refresh (later, only if v1 proves the demand) | Later, not v1 |

**Order:** mac first, Windows follows (one line: Windows follows with its own overlay window + WinRT OCR; no detail here). Shares the capture pipeline with §§1–6 (same menubar submenu, same SCK work) — build the capture steps first, then the translator on top. New feature, after the current post-reset work, only when Manh says so. It does not touch the translation/provider logic — one new module + one submenu item.

- **Relation to SeeLess:** the Android side has the same plan (OCR screen translate, overlay at the exact positions — see the Lens research, `~/workspace/research_notes/google-lens-screen-translate-intent-20261201-1931/report.md`). The mac design here (frozen snapshot + dismiss-on-change, per-paragraph batching, fitting ladder) is the shared design, adapted per platform. The Android work lives in the SeeLess repo.

### 7.6. Xiaomi scroll & auto-retranslate (HyperOS 3) — second-hand findings; APK NOT obtained (09/12/2026)

- **What Manh wanted to study:** Xiaomi's Translate app (`com.xiaomi.aiasst.vision`, GetApps) — screen translate + scroll & translate automatically (each time the screen scrolls, it re-translates the screen once), with a float panel. **The APK could NOT be downloaded from this VM** — every curl route failed (APKPure/APKMirror Cloudflare-blocked; GetApps global 404; `app.mi.com` returns a JS SPA shell; APKCombo 410; otree.pro lists the file but serves it via its app/Telegram bot, no direct link in the HTML). Full attempt log: `~/workspace/research_notes/xiaomi-translate-apk-20261209/README.md`. No static analysis was done — **do not cite anything below as APK-verified.** The file must come from Manh or a browser download.
- **What HyperOS 3 does (official changelog, verified):** "Translate images effortlessly: You can translate the content captured by your camera or seen on your screen **with continuous translation as you scroll**." (HyperOS 3 changelog, Xiaomi Hyper XiaoAi section, reproduced on xmfirmwareupdater.com for multiple devices.) This is the scroll & auto-retranslate model: the overlay re-translates as the user scrolls, continuously.
- **The pre-HyperOS-3 overlay is a frozen one-shot (user reports, verified):** Xiaomi Community Việt Nam, 2026-05-18 (Xiaomi 17 ProMax, HyperOS 3.0.306): users report the translation overlay has no scroll support — no way to scroll to translate as you go; after tapping translate and dragging, it behaves like Circle to Search, annoying when reading longer texts. The older overlay is the same frozen one-shot TransPeek's v1 plans (§7.3d) — and users explicitly want the scroll-and-retranslate behaviour HyperOS 3 then added.
- **Version metadata (APKMirror + otree.pro, not the APK):** latest 5.14.5.40 (Nov 25, 2026, CN ROM build, min Android 10, target SDK 16), SHA-256 `4623f7d4…337e75`; APKMirror latest 5.14.3.40 (Sept 18, 2026, 46.79 MB). Published as "AI Subtitles" / "Translate" / "Mi AI Translate", same package. Size grew from ~1 MB (v1.0.x, 2021) to ~44–47 MB (v5.x, 2024–2026); the 4.2.1 notes (2022) say "no online ai translation, only offline real-time subtitles" — the app historically bundles offline models.
- **Google Lens APK: not downloaded, judged not necessary.** Uptodown lists Lens 1.18.250731009, but its download is gated by a Cloudflare Turnstile challenge. Lens behaviour is already documented (§7.2 + the Lens intent research); the Xiaomi app was the priority because it is the only one with the scroll model.
- **Design contrast — frozen one-shot (TransPeek v1) vs live re-translate on scroll (Xiaomi HyperOS 3):**

| | TransPeek v1 (frozen one-shot, §7.3d) | Xiaomi HyperOS 3 (live, scroll & re-translate) |
|---|---|---|
| Capture | One fullscreen capture | Re-capture after each scroll |
| OCR + translate | Once, then the overlay is a static image | Re-run on the new screen content after each scroll |
| Overlay lifetime | Dismissed when the screen changes | Refreshed in place; the float panel stays on screen with controls (language, close) |
| Cost | 1 OCR + 1 batched translation per lookup | 1 OCR + 1 translation per scroll step — needs a throttle/debounce (only re-translate when the content actually changed, not on every scroll event) and a scroll detector |
| Scroll detection | Not needed (dismiss-on-change) | The missing piece to design: on mac, scroll in OTHER apps is not observable directly — candidates are Accessibility scroll notifications (`AXUIElement` observers) or re-screenshot + pixel-diff polling; on Android (SeeLess), Accessibility `TYPE_VIEW_SCROLLED` events or re-screenshot + diff |

- **What the live model would need if TransPeek ever builds it (later, not v1):** (1) a scroll/change detector (mac: AX notifications or screenshot diffing; Android: `TYPE_VIEW_SCROLLED` or diffing); (2) a re-translate loop with debounce — re-translate only when the content changed, and only the newly visible part where possible; (3) overlay refresh without flicker (replace boxes in place rather than rebuilding the whole overlay); (4) a cost guard — the 429 budget the panel already watches applies per scroll step, so the loop must be throttled. The float panel concept (Xiaomi shows floating controls while translating) maps to TransPeek's menubar submenu as the trigger + the overlay itself staying click-through; a separate floating control panel is a v2 idea, not v1.
- **Pro gating — DECIDED (Manh, 09/12/2026): the live scroll & auto-retranslate model is a Pro feature.** When it is built, the code carries an on/off flag (same pattern as word-sync's `ProGate.wordSyncEnabled` — one flag to enable the live model or fall back to the frozen one-shot), unlocked by a one-time purchase (TransPeek Pro is one-time, ~99k–199k VND / ~$5–10, no subscription). The frozen one-shot (§7.3d) stays free. SeeLess pricing is TBD — the flag pattern carries over, the price does not.
- **Android-specific findings live in the SeeLess repo** (`docs/TASK_QUEUE.md`, FEAT-OCR-SCREEN row): capture via MediaProjection or Accessibility `takeScreenshot()`, scroll detection via `TYPE_VIEW_SCROLLED`, and the pointer back to this doc (§7) as the shared design home.

### 7.7. Circle to Search — select a region → image search, on the SAME screen as the fullscreen translator (Manh, 09/12/2026)

- **One screen, not a separate feature (Manh, 09/12/2026):** Circle to Search lives on the same screen as the fullscreen translator (§7). While the translate overlay is showing the translated text in place of the original, the user can also circle any region — Google then finds visually similar images (clothes, items, text, brands, objects…). The overlay is one surface with two actions: translate text in place + circle to image-search.
- **Interaction consequence:** the translate overlay is click-through (§7.3d), but circling needs the overlay to take the gesture. So the overlay has two input modes: view-only translate (click-through, clicks pass to the app beneath) and circle-capture (the overlay takes the circle gesture, captures that region, hands it to image search). How the user switches between them (e.g. a float-panel button, or a modifier key) is undecided — design it when the overlay is built.
- **Open question — what does the circle capture when the region contains text? (Manh to check live on the Xiaomi app):** when the user circles a region that includes text, does the circle capture the TRANSLATED text (the overlay as shown), or does it revert to the ORIGINAL text and capture that instead? The answer decides what the image search receives (translated-text image vs original-text image) and whether the overlay must hide/revert during the circle gesture. Do not guess — verify on the real app.
- **Android — no trigger, self-build:** there is NO way to trigger Google Lens / Circle to Search itself. Circle to Search is a Pixel/Samsung system feature (hold the navigation bar / home button, circle the thing) with no public API; and the 2026-12-01 Lens research already proved no official Intent/deep-link opens Lens in Translate mode. So SeeLess builds it itself, learning the UX: capture the selected region itself (same capture as §7 / FEAT-OCR-SCREEN) → send the image to Lens via `ACTION_SEND` — Lens accepts shared images (documented since Lens 1.1; current guides: open a photo, tap Share, choose Lens; verify the exact intent filter at implementation time) — with fallback to the Lens web upload (`lens.google.com/upload`) in a Custom Tab. That is Lens search mode, not Translate mode — the Translate-mode block does not apply here.
- **PC — deferred, discuss later (Manh, 09/12/2026):** on desktop it will drag a SQUARE like the OCR capture (not a circle gesture), then open a new tab in the default browser. No design yet; the PC shape is only noted here so the Android plan does not assume it.
- **Plan home:** Android plan in the SeeLess repo (`docs/TASK_QUEUE.md`, FEAT-CIRCLE-SEARCH row — same overlay screen as FEAT-OCR-SCREEN); this section is the shared note. No build decision yet.

---

## Appendix: evidence quoted (for re-checking)

| Claim | Source |
|---|---|
| ctdoshot: Swift 5.9, macOS 13+, MIT, menu-bar app, ScreenCaptureKit in-process (no CLI) | `TIPC1110/ctdoshot` README.md + `Sources/ctdoshotCore/CaptureEngine.swift` (HEAD `db8dbdd7`, read 09/12/2026) |
| Scrolling loop: synthetic wheel event (−3 lines) → 250 ms → re-capture → stop on identical frame; stitch by grayscale row-MSE overlap | `CaptureEngine.swift` (`performScrollingCapture`, `postScrollWheel`, `imagesLikelyEqual`) + `ScrollStitcher.swift` (`stitch`, `append`, `rowMSE`) |
| Window capture: frontmost app's largest window via `SCContentFilter(desktopIndependentWindow:)` | `CaptureEngine.swift` (`captureFrontmostWindow`) |
| Video: `SCStream` + `AVAssetWriter`, MP4/H.264, mic, pause/resume | `ScreenRecorder.swift` (849 lines) |
| Apple recommends `SCContentSharingPicker` over building your own selection UI; add `NSScreenCaptureUsageDescription`; request Screen Recording first | Apple Developer Documentation, ScreenCaptureKit framework page (read 09/12/2026) |
| `SCScreenshotManager` = single-frame capture; `captureImage` on macOS 14+ | WWDC23 session 10136 notes + guides citing Apple docs (direct Apple doc page for the class could not be text-extracted — see not-verified) |
| `CGWindowListCreateImage` deprecated 14.0, obsoleted 15.0, "Please use ScreenCaptureKit instead" | `CGWindow.h` in the macOS 27 SDK, quoted in the NoSleepLab note (2026) |
| `screencapture` CLI: `-i` crosshair, `-U` toolbar, `-J` style, `-v`/`-V` video, `-g`/`-G` audio, `-l` window ID | `screencapture` man page (ss64/leancrew mirrors + hands-on test on macOS 27.0.1, 2026) |
| Shortcuts: Shift-Cmd-3/4/5, Control = clipboard; Screenshot app in Utilities | Apple Support, "Take screenshots or screen recordings on Mac" |
| `CGEventPost` needs Accessibility (`AXIsProcessTrusted`); App Sandbox blocks injection; synthesized events may not reach hotkey matchers | pixelactions research notes, Oriel docs, nick-liu.com (macOS 26.5 Tahoe case) |
| TransPeek today: `/usr/sbin/screencapture -i` via `Process`; Vision → Tesseract OCR; permissions polled (Accessibility + Screen Recording) | `TranManhTuanLabs/TransPeek` main (08/12/2026): `Sources/Core/OCR/ScreenCaptureOCR.swift`, `Sources/Core/Permissions/PermissionManager.swift` |
| Entry point decided: menubar → submenu (window capture, screenshot, video recording, scrolling capture) | Manh, 09/12/2026 |
| Fullscreen Translator spec: 1 click menubar → submenu, whole screen, translation at the exact original positions, hide the original with a white/gray background | Manh, 09/12/2026 |
| Lens pipeline: character-level boxes → lines (Hough) → blocks/columns → reading order; NMT translates sentences; overlay redistributes into similar-length lines, matches font size + colors (luminosity heuristic) | Google Research blog 2019, via VR/AR Wiki (`vrarwiki.com/wiki/Google_Lens`) |
| Lens GAN blending (Sept 2022, rolled out Feb 2023, Android 6 GB+ RAM) | VR/AR Wiki timeline |
| Vision: `VNRecognizedTextObservation.boundingBox` per line; `VNRecognizedText.boundingBox(for:)` box of any substring (word boxes); accurate path tokenizes on whitespace | Apple Developer Documentation, `VNRecognizedText` (developer.apple.com/documentation/vision/vnrecognizedtext); "Recognizing Text in Images" |
| TransPeek today: `OcrProvider` returns `String` only — boxes discarded (`VisionOCRProvider` joins `topCandidates(1)` strings); Google provider parses `json.sentences[].trans` from `translate_a/single` | `TranManhTuanLabs/TransPeek` main (09/12/2026): `Sources/Core/OCR/IOcrProvider.swift`, `VisionOCRProvider.swift`, `TesseractOCRProvider.swift`, `Sources/Services/Providers/GoogleTranslateProvider.swift` |
| Overlay window pattern proven in TransPeek: borderless non-activating `NSPanel`, `isOpaque = false`, `backgroundColor = .clear`, `ignoresMouseEvents = true`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]` | `Sources/UI/ReadingIndicator/ReadingIndicatorOverlay.swift` (main, 09/12/2026) |
| Bob: menu-bar, ⌥+S screenshot translate, results in a translation window; closed source (repo = docs/feedback only) | ripperhe/Bob README + DeepWiki (Translation Features) |
| Easydict: GPL-3.0, ~14.2k stars, macOS 13+, ⌥+S screenshot translate, Vision OCR, results in a window (not in-place overlay) | tisfeng/Easydict README + easydict.app docs |
| Pot: GPL-3.0, Tauri/Rust, floating window on hotkey, repo ARCHIVED Sept 2026, last release 3.0.7 (2025-05-10) | pot-app/pot-desktop (repopicks + awesome-translation-tools) |
| TranScreen: GPL-3.0, macOS 15+, Swift 6, SCK + Vision + Translation; true in-place overlay (⌘E region, ⌘M realtime regions up to 8) | scoltzero/TranScreen README |
| Screen Translate: overlay translation ⌥⇧O with 4 grouping styles (Paragraph/Diagram/Line by Line/Table), Live Translate ⌥⇧L; license not verified | scrtrans.hopeesolutions.com user guide |
| Transparent: commercial ($4.99), click-through glass, re-reads 10×/s, hover shows original, on-device macOS Translation models, Accessibility to read text | transparent.vision |
| ciddwd/overlay-translator (Android): Apache-2.0, MediaProjection/Shizuku, BLOCKS mode / floating window, floating-ball tap = full-screen translate, v0.4.7 (2026-09-13) | github.com/ciddwd/overlay-translator (hysenlabs + ai-tldr summaries) |
| aidanpark/screen-translator (Android): PolyForm Noncommercial 1.0.0 — noncommercial use only, do not copy | github.com/aidanpark/screen-translator README |
| HyperOS 3: "translate ... with continuous translation as you scroll" (Xiaomi Hyper XiaoAi) | HyperOS 3 changelog, reproduced on xmfirmwareupdater.com (multiple devices, OS3.0.x) |
| Pre-HyperOS-3 overlay has no scroll support; users want scroll-to-translate; language picker labels Vietnamese as 越南语 | Xiaomi Community Việt Nam post, 2026-05-18 (Xiaomi 17 ProMax, HyperOS 3.0.306) |
| `com.xiaomi.aiasst.vision` latest 5.14.5.40 (Nov 25, 2026, CN ROM, min Android 10, target SDK 16), SHA-256 `4623f7d4…337e75`; APKMirror latest 5.14.3.40 (46.79 MB) | otree.pro/en/hyperos/apps/aivision; APKMirror version list |
| Xiaomi APK download attempts failed (APKPure/APKMirror Cloudflare, GetApps 404, otree.pro JS-gated, APKCombo 410) — no APK obtained | Attempt log: `~/workspace/research_notes/xiaomi-translate-apk-20261209/README.md` |
| Google Lens 1.18.250731009 on Uptodown; download gated by Cloudflare Turnstile | google-lens.en.uptodown.com/android/download |

## Not verified

- Whether a synthesized Cmd+Shift+5 (via `CGEventPost`) actually triggers the system screenshot shortcut — no source read here tested it; do not build on it.
- What happens when another app launches Screenshot.app programmatically (via `NSWorkspace`) — whether the toolbar appears; not verified, needs a spike test before use.
- `SCScreenshotManager.captureImage` macOS 14+ availability — stated by WWDC23 notes and multiple guides citing Apple docs, but the direct Apple doc page for the class returned no extractable text during this research.
- ctdoshot's video recording completeness — `ScreenRecorder.swift` exists (849 lines) but the README roadmap still lists video as planned; treat as a pattern to copy, not a finished feature.
- ctdoshot's scrolling reliability on real apps (sticky headers, lazy loading, apps ignoring synthetic wheel events) — the repo itself lists stitch reliability as still planned; not run-tested here.
- Windows native capture path — not researched in this report (Windows follows later).
- Bob's "lays the translation over the screenshot itself" mode — mentioned in one secondary source (JikeFan), not confirmed from Bob's own docs; Bob is closed source either way.
- Screen Translate (tam-hopee/screen-translate) license — repo lookup returned 404 during this research; do not copy code until checked.
- TranScreen's exact overlay implementation (how it draws/fits text) — README-level only; not read in source.
- Whether `screencapture` with no flags captures all displays or only the main display — SCK is the recommended path (it lists displays explicitly); confirm at implementation time.
- The exact window level the fullscreen overlay needs — the existing `ReadingIndicatorOverlay` sets no explicit level in its file; verify at implementation time (`.screenSaver` is the usual choice for drawing above the frontmost app).
- Tesseract TSV word boxes vs the `TesseractSwiftClient` wrapper in TransPeek (it returns text only today) — the Vision word-box path (`boundingBox(for:)`) is the primary route; the Tesseract path is the fallback.
- Xiaomi APK internals (scroll detection method, re-translate trigger, float panel activities/services, capture method, on-device vs cloud translation) — no APK obtained; needs the file from Manh or a browser download, plus a live run on a real Xiaomi phone to settle the scroll→retranslate loop timing.
