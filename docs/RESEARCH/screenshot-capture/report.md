# System Screenshot Trigger + Scrolling Capture — Research Report

- Date: 2026-12-09
- Sources: ctdoshot repo (`TIPC1110/ctdoshot`, HEAD `db8dbdd7`, read 09/12/2026); Apple Developer Documentation — ScreenCaptureKit framework page (read 09/12/2026); Apple Support, "Take screenshots or screen recordings on Mac" (read 09/12/2026); the `screencapture` man page (ss64/leancrew mirrors + a hands-on test on macOS 27.0.1, 2026); TransPeek mac code on main (08/12/2026): `Sources/Core/OCR/ScreenCaptureOCR.swift`, `Sources/Core/Permissions/PermissionManager.swift`.
- Status: planned, no build decision by Manh yet. Mac first, Windows follows. Entry point decided by Manh 09/12/2026: menubar → submenu (see §5). New feature, after the current post-reset work, only when Manh says so.
- Headline: **There is no public API to invoke the system screenshot UI (crosshair / Cmd+Shift+5 toolbar) — the closest native equivalents are the `screencapture -i -U` CLI (which shows the system's own crosshair + toolbar) and ScreenCaptureKit's `SCContentSharingPicker` (the system picker for choosing a display/app/window).** TransPeek already uses the CLI for region capture; the plan is ScreenCaptureKit in-app for window/screenshot, SCStream + AVAssetWriter for video, and ctdoshot's scroll-and-stitch loop (MIT-licensed, copyable) for scrolling capture. No new permissions are needed — Screen Recording + Accessibility are already required.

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

## Not verified

- Whether a synthesized Cmd+Shift+5 (via `CGEventPost`) actually triggers the system screenshot shortcut — no source read here tested it; do not build on it.
- What happens when another app launches Screenshot.app programmatically (via `NSWorkspace`) — whether the toolbar appears; not verified, needs a spike test before use.
- `SCScreenshotManager.captureImage` macOS 14+ availability — stated by WWDC23 notes and multiple guides citing Apple docs, but the direct Apple doc page for the class returned no extractable text during this research.
- ctdoshot's video recording completeness — `ScreenRecorder.swift` exists (849 lines) but the README roadmap still lists video as planned; treat as a pattern to copy, not a finished feature.
- ctdoshot's scrolling reliability on real apps (sticky headers, lazy loading, apps ignoring synthetic wheel events) — the repo itself lists stitch reliability as still planned; not run-tested here.
- Windows native capture path — not researched in this report (Windows follows later).
