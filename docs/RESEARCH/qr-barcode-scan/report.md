# QR / Barcode Scanning for TransPeek — Research Report

- **Date:** 2026-12-07
- **Scope:** research only, no code. Triggered by Manh (chat TTS, 2026-12-06): check whether TransPeek is missing QR/barcode scanning, using [qr-snip](https://github.com/IsaacJoel06/qr-snip) as the starting sample, plus 1–2 comparable sources.
- **Status:** ready for Manh's decision. Synced to `docs/RESEARCH/qr-barcode-scan/report.md` on 2026-12-08.

## 1. What qr-snip is — and is not

qr-snip (IsaacJoel06/qr-snip, MIT, 202 stars, created 2026-11-15, 13 commits, HEAD `405181b`) is a **browser extension** (Manifest V3, Chrome/Edge/Firefox), not a desktop app.

What it does (verified from `README.md`, `background.js`, `content.js`):

- **Capture:** `chrome.tabs.captureVisibleTab` (PNG of the visible browser tab) → user drags a rectangle over the code; or right-click an image → "Scan QR in this image" (direct canvas decode, screenshot crop as CORS fallback).
- **Decode:** bundled `jsQR` (QR codes **only** — no 1D barcodes, no Aztec/DataMatrix/PDF417). Multi-pass pipeline worth noting:
  1. Original crop + 10% white quiet-zone padding.
  2. 2x / 3x nearest-neighbour upscale.
  3. Grayscale + contrast stretch + Otsu binarisation (also on the 2x upscale).
  4. Downscale to 800 px max side for large crops.
  All passes use `inversionAttempts: 'attemptBoth'` (also reads inverted codes).
- **Security model (the part most worth copying):** never auto-opens a decoded link; blocks `javascript:` / `data:` / `vbscript:` / `file:` payloads outright; warns on `http://`, punycode/homoglyph domains, and known URL shorteners (`bit.ly`, `tinyurl.com`, `t.co`, …) before the user opens anything. Fully offline, no network calls.
- **Limits:** browser tabs only — it cannot scan a code in another desktop app, a PDF viewer, or a video call; QR only; Firefox for Android unreliable (author's own known-issue note).

**Verdict on qr-snip as a sample:** it is a good *pattern* reference (capture → crop → multi-pass decode → safety-screened result) but **not reusable code** for TransPeek: it is JavaScript for a browser extension, QR-only, and its capture is limited to browser tabs. TransPeek already has the harder half — system-wide screen capture — and only lacks the decode step.

## 2. What TransPeek can do today

Verified against the real repos (main branch, 2026-12-07).

| | macOS (`TranManhTuanLabs/TransPeek`) | Windows (`TranManhTuanLabs/TransPeek-Windows`) |
|---|---|---|
| Screen-region capture | Yes — OCR Screen Translate (`⌥ S`), Screen Recording permission | Yes — OCR Screen Translate from tray, capture saved to `%LOCALAPPDATA%\TransPeek\ocr-capture.png` |
| Text recognition | Apple Vision (primary, `vi-VN` + `en-US` default); Tesseract 5.5.2 fallback, Apple Silicon only (`docs/FEATURES/OCR_TEXT_CAPTURE.md`) | Tesseract default (123 languages, `tessdata_best`); `Windows.Media.Ocr` fallback (`docs/FEATURES/OCR_AND_LANGUAGES.md`) |
| QR / barcode decode | **No — nothing decodes codes** | **No — nothing decodes codes** |

So the gap is exact and narrow: TransPeek can already capture any screen region and read *text* from it, but a QR code on screen — Wi-Fi login, payment, 2FA setup, a link on a slide — returns nothing, because OCR sees no text in it. The capture pipeline, the panel UI, and the permissions are all already built; only a decoder is missing.

## 3. Decoder options

| Option | Formats | mac | Windows | Cost / notes |
|---|---|---|---|---|
| **Apple Vision `VNDetectBarcodesRequest`** (same Vision framework already used for OCR) | QR, Micro QR, Aztec, DataMatrix, PDF417, EAN-8/13, UPC-E, Code 39/93/128, Codabar, ITF-14, GS1 DataBar | Native, macOS 10.13+, no new dependency, no size cost. Returns payload + symbology + bounding box per code; detects several codes in one image. | — | Recommended for mac. Same `CGImage` the OCR path already produces; one extra request next to `VNRecognizeTextRequest`. |
| **ZXing.Net** (NuGet, Apache-2.0, `micjahn/ZXing.Net`, v0.16.11) | QR, DataMatrix, Aztec, PDF417, EAN/UPC, Code 39/93/128, ITF, Codabar, MSI, RSS-14 | — | Native C#, fits WinUI. For .NET 5+ needs a `ZXing.Bindings.*` package (SkiaSharp / ImageSharp / System.Drawing) for image input. | Recommended for Windows. Pure managed code, no native build step. One independent comparison (2026) found it misses ~1 in 6 damaged thermal-print labels — fine for clean on-screen codes. |
| **zxing-cpp** (Apache-2.0, 2.1k stars) | Widest: everything above + Micro QR, rMQR, MaxiCode (partial), EAN-5/2, DataBar Expanded, etc. | Swift Package exists; C++20, zero third-party deps | WinRT wrapper exists | One library could serve both platforms, but it adds a C++ dependency to a "pure Swift, 4 dependencies, ~7 MB" mac app and a native-interop layer on Windows. More power than on-screen scanning needs. |
| jsQR (what qr-snip uses) | QR only | — | — | Do not port: JS-only, QR-only, weaker than the native options above. Only its *preprocessing* idea (upscale + Otsu) is worth borrowing for small/low-contrast codes. |

No native Windows equivalent of Vision exists: `Windows.Media.Ocr` reads text only, and the `BarcodeScanner` API is for POS hardware scanners, not image decoding — so Windows needs a library (ZXing.Net).

## 4. Recommendation

**Yes — add code scanning. It is a small, natural extension of "peek at anything on screen", not a new product direction.**

Suggested shape (mac first, Windows follows — same order as usual):

1. **Reuse the existing capture.** Same `⌥ S` region capture (and the same capture on Windows). After capture, run barcode detection on the image *before / alongside* text OCR: if a code is found, show its payload; if not, fall through to OCR exactly as today. No new permission, no new shortcut, no new panel.
2. **Result handling — copy qr-snip's safety model:** show the decoded text with Copy; for URL payloads show an "Open link" button only on user tap, with a warning for `http://`, punycode/lookalike domains, and shorteners; never open automatically; refuse `javascript:` / `data:` / `file:` payloads. QR codes are a classic phishing vector, so this is not optional polish.
3. **Scope for v1:** on-screen codes only (from the region capture). No camera scanning — a desktop menu-bar app has no camera flow, and the capture already covers every code the user can see. Multi-code images: show a list if Vision/ZXing returns several.
4. **Do not unify on one decoder.** Follow the existing per-platform pattern (Vision vs Tesseract/Windows OCR already differ): Vision on mac, ZXing.Net on Windows. zxing-cpp would unify the decoder but breaks mac's minimal-dependency story for no user-visible gain.

**Difficulty:**

| | Difficulty | Why |
|---|---|---|
| mac | **Low** — ~1 small feature, a day or two incl. tests | Vision framework already linked; `VNDetectBarcodesRequest` is ~10 lines on the captured `CGImage`; panel + capture + permissions already exist. Main work is result UI + the safety warnings. |
| Windows | **Low–medium** | Same flow, but a new NuGet dependency (ZXing.Net + a Bindings package) and its image-format plumbing; plus per-format testing. No native API to lean on. |
| Cross-cutting | Small | Preprocessing for tiny/low-contrast codes (upscale + binarise, borrowed from qr-snip) only if testing shows misses; security-warning copy; test images per symbology. |

**Suggested order:** mac first (nearly free, proves the UX), then Windows with ZXing.Net. Keep it out of the current post-reset Windows queue until Manh says so — it is a new feature, not a fix.

## 5. Sources

- qr-snip repo + README — https://github.com/IsaacJoel06/qr-snip (HEAD `405181b`, 2026-12-06)
- qr-snip `content.js` (multi-pass `jsQR` decode, L1380–1582) and `background.js` (`captureVisibleTab`, L33–71) — same repo
- TransPeek mac `docs/FEATURES/OCR_TEXT_CAPTURE.md` (Vision primary, Tesseract arm64-only fallback) — https://github.com/TranManhTuanLabs/TransPeek
- TransPeek-Windows `docs/FEATURES/OCR_AND_LANGUAGES.md` (Tesseract default, Windows OCR fallback) — https://github.com/TranManhTuanLabs/TransPeek-Windows
- zxing-cpp README (formats, Swift Package, WinRT wrapper) — https://github.com/zxing-cpp/zxing-cpp
- ZXing.Net — https://github.com/micjahn/ZXing.Net (via NuGet v0.16.11; comparison notes from c-sharpcorner.com 2026 roundup)
- Apple Vision `VNDetectBarcodesRequest` — Vision framework, macOS 10.13+; symbologies per `VNBarcodeSymbology` (`.qr`, `.ean13`, `.code128`, `.aztec`, `.dataMatrix`, `.pdf417`, …); modern Swift API is `DetectBarcodesRequest` (iOS 18+/macOS 15+)
