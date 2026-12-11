# AI Context — TransPeek (mac)

> Context for an AI working in this repo. Working rules: `AGENTS.md`.
> Current state: `PROJECT_STATE.md`. Docs map: `STRUCTURE_MAP.md`.
> Last updated: **2026-12-12** (was stale at v0.1.3 — see §6).

## 1. What the app is

- **TransPeek (mac)**: translator / word lookup / listening (TTS) / OCR app for macOS,
  forked from MoePeek (cosZone), rebuilt as an English-learning app.
- **Direction (Manh decided):** (1) translation/lookup first, OCR supports it; (2) TTS is
  a main feature for LISTENING to text instead of reading it. Both share one float icon:
  **HOVER → translate; CLICK → listen**.
- Repo: `TranManhTuanLabs/TransPeek`, branch `main`, public.
- Current version: **v0.1.17** (published 2026-12-04). Main is bumped to **0.1.18**.
- Separate Windows build: `TranManhTuanLabs/TransPeek-Windows` (WinUI 3 + C#).

## 2. Stack

- **Swift 6, macOS 15.0+** (Apple Silicon + Intel), Tuist project.
- **Bundle ID:** `com.tranmanhtuanlabs.transpeek`. **URL scheme:** `transpeek`.
- **Updater:** Sparkle. **CI signing:** self-signed cert 'TransPeek Self-Signed 100Years'.
- Every code push builds the app (the old `[build-app]` gate was removed 2026-11-18).
- UI language is English first; Vietnamese comes later, when the app is finished.

## 3. Big decisions already made (details: `SPEC-v0.1.md`)

- **Translate:** Google Translate, 249 languages; flip target by the user's favorite
  (do NOT hardcode the ENG–VIE pair).
- **OCR:** mac Vision is primary; Tesseract fallback **shipped** (M3, PR #10, 2026-11-21,
  Apple Silicon only, 34 recognition languages).
- **TTS:** M2 **shipped** (PR #9, 2026-11-21): system voices, Read speaker, speaker law,
  word-sync (temporarily free behind `ProGate.wordSyncEnabled`). M4 ElevenLabs + VieNeu
  (cloud TTS, BYOK) not started. Do NOT use Edge TTS. Fast Read / RSVP: **shipped**
  (Style 1 Focus + Style 2 Basic, Full window + Lite panel + rest window, one `WordPlayer`
  engine); Model A was the practical direction, Model B was NOT built.
- **Panel:** design locked mac + Windows 16/11 (default open size, minimum, output cap
  260pt, auto-fit, snap-back); panel UX doc is written
  (`docs/UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`).
- **No Rust rewrite, no Rust core (Manh, 2026-12-12):** TransPeek stays
  Swift on macOS and C# + WinUI 3 on Windows. The two strongest reasons:
  (1) the bridge libraries Rust would need for the OS APIs this app lives
  on (macOS Accessibility, Vision OCR, AVSpeechSynthesizer; Windows UI
  Automation, Windows.Media.Ocr, SpeechSynthesis) are incomplete, stale,
  or unmaintained — when Apple or Microsoft updates an API, the bridge
  breaks with it, and this app would own the repair; (2) Swift calling
  Apple APIs and C# calling Microsoft APIs is the official path, with
  full documentation and errors that are easy to look up, while routing
  through Rust only adds a fragile layer in the middle. Even a hybrid
  Rust core (pure logic only, native UI + OS calls) still adds an FFI
  bridge to maintain, and the heavy part of TransPeek is OS integration,
  not shared computation — so the benefit does not outweigh the risk.
  Revisit only if the shared pure logic grows large and the two native
  implementations start diverging badly. Same reasoning already rejected
  Tauri on Windows (2026-11-07).
- **Release:** dispatch-only release workflow (Direction B: ship exactly the Tests-green
  build for that commit); Apple Developer Program $99/year deferred; notarize kept as a
  backup.
- **CI:** every code push builds + pre-release; docs-only changes do not trigger CI.

## 4. Key files

- Spec: `docs/SPEC-v0.1.md`.
- CI: `.github/workflows/test.yml` (tests + pre-release), `.github/workflows/release.yml`.
- CI setup: `docs/GIT-CI-BUILD-SETUP.md`.
- Panel UX: `docs/UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`.
- Status: `docs/PROJECT_STATE.md`, `docs/TASK_QUEUE.md`, `docs/MASTER_PLAN.md`.

## 5. The user

- **Manh**: speaks Vietnamese; not from an IT background, learning, vibecoding with AI.
  Wants the AI to teach gradually while working, and to correct a wrong technical term
  the moment he says it. Decides fast, wants end-to-end work, batches 2–3 fixes into
  1 commit + 1 test round.

## 6. Why this file was rewritten (2026-12-09)

- It went stale after ~21/11 and was still saying v0.1.3, "M2 not started", "Tesseract
  M3 delayed", and "build only with `[build-app]`" — all wrong by 09/12 (v0.1.17, M2/M3
  shipped, the gate removed 18/11). A stale context file makes every new AI session
  start from wrong facts. Rule added in `AGENTS.md` §10 (09/12/2026): status docs
  (`AI_CONTEXT.md` included) are updated in the same round as the work they describe.
