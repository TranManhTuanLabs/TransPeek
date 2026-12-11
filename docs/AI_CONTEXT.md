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

## 3. Big decisions already made (full log with reasons: `DECISIONS.md`)

- Translation/lookup first, TTS is the other main feature; hover →
  translate, click → listen. Google Translate 249 languages, Vision
  OCR primary with Tesseract fallback, system-voice TTS with
  word-sync, Fast Read shipped (Style 1 Focus + Style 2 Basic, one
  `WordPlayer` engine), panel design locked across mac + Windows.
- **No Rust rewrite, no Rust core (2026-12-12)** — Swift on macOS,
  C# + WinUI 3 on Windows; reasons in `DECISIONS.md`.
- Release is dispatch-only (Direction B); every code push builds the
  app, docs-only changes do not trigger CI.
- When a new decision is locked, record it in `DECISIONS.md` in the
  same round; hard-bug lessons go to `TROUBLESHOOTING.md`, not into
  `CHANGELOG.md` or `TASK_QUEUE.md`.

## 4. Key files

- Spec: `docs/SPEC-v0.1.md`.
- Decisions with reasons: `docs/DECISIONS.md`. Hard-bug lessons: `docs/TROUBLESHOOTING.md`.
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
