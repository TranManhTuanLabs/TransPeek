# Master Plan — TransPeek (mac)

> Status: **maintained** — the overall roadmap, updated as Manh decides each step.
> Last updated: **2026-12-09**.
> Note: `docs/CHANGELOG.md` and `docs/PROJECT_STATE.md` are stale (last updated 2026-11-23, still on v0.1.11–0.1.12 / CI341) — this plan is the newer record. They need a catch-up pass.

## 1. Version

- Current stable: **v0.1.17** (published 2026-12-04). Main is bumped to **0.1.18** (`b3e5c810`).
- Releases: dispatch-only via the release workflow; a release ships exactly the Tests-green build for that commit (no re-test, no rebuild). Branch previews: `v<version>-<run>-branch` (feature branches; the preview toggle is OFF on mac).
- Apple Developer Program ($99/year): **deferred** — signing stays self-signed / ad hoc (CI cert "TransPeek Self-Signed 100Years", in place since 2026-11-11).

## 2. Roadmap

- **M1: done.**
- **M2 (TTS): done** — system TTS + Read speaker + speaker law + word-sync (PR #9, 2026-11-21; speaker law 2026-11-26; WordPlayer 2026-11-30). See §3.
- **M3 (OCR): done** — Vision + Tesseract fallback (Apple Silicon only), 34 languages (PR #10, 2026-11-21). See §3.
- **M4: not started** — ElevenLabs + VieNeu (cloud TTS, BYOK) + download-external-engine button.
- **M5: partly done** — release flow (dispatch-only, SemVer single source of truth, auto-bump + published-version guard) done; notarize deferred with the Developer Program; Sparkle auto-update not started.

## 3. Status by feature — what is done (updated 2026-12-09)

| Feature | Status | Evidence |
|---|---|---|
| Highlight | **Shipped** (stable v0.1.17) | Layers Underline / Word / Sentence / Paragraph (cluster) / Block + vertical line; Settings "Highlight colors" with presets and per-layer Show toggles; fallback chain layer → sentence → paragraph (never block); hide-while-scrolling. Commits 2026-11-26–28 (`1e8f8385`, `088cec92`, `e4e32870`, `4ed5ae63`). Defaults (Manh 2026-11-28): underline #FFD9A6, Word #FFC2D1, sentence #5666F0, paragraph #8CBFFF, block #BFF2B3. |
| Word-sync | **Shipped** (stable v0.1.17), temporarily free | The voice drives the highlight (`willSpeakRangeOfSpeechString` → `TokenIndexMap` → `WordPlayer` cursor); WPM timer driver as the second driver; resume from the exact stopped word (WordPlayer steps 1–2e, 2026-11-30, `64a2b54c`–`dff9431e`). Temporarily free behind `ProGate.wordSyncEnabled` (default true); planned as a Pro feature. Spec: `docs/FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md`. |
| OCR | **Shipped** (stable v0.1.17) | Vision + Tesseract fallback (Apple Silicon only; Intel uses Vision only), 34 recognition languages, collapsible language list, download-missing-data button (PR #10, `da885ae8`, 2026-11-21, CI331 green). Spec: `docs/FEATURES/OCR_TEXT_CAPTURE.md`. |
| TTS | **Shipped** (stable v0.1.17) | System voices only (`AVSpeechSynthesizer`). Speaker law (one speaker = Play/Pause toggle, one voice at a time, separate indicator, 2026-11-26, `550e3b6f` / `a2a7982e`); Read speaker with voice picker + 0.6×–4× speed (PR #4, 2026-11-18; PR #9, 2026-11-21). Cloud TTS is M4, not started. |
| Auto-switch voice | **Shipped** (stable v0.1.17) | Layer 1 (panel: source voice for source text, target voice for translation) + Layer 2 (per-segment detection: word-level `LanguageSegmenter` with `NLLanguageRecognizer`, one utterance + one voice per segment, queued upfront; on-page `SpeechPlayer` speaks segments) — merged via PR #13, 2026-12-03 (`63482fde`). Short-word rules in code (≤3-letter English distrusted; stricter rule for 4-letter words). |
| RSVP / Fast Read | **Shipped** (stable v0.1.17) | Full window + Lite panel + rest window, one engine (`WordPlayer`) + one ViewModel; styles Focus (RSVP) and Basic; WPM 50–2000 (default 500), focus size 40–450 (default 80), context 25–100% (default 40%); swipe scrub and trackpad gestures (PR #4, 2026-11-18; PR #7; PR #9, 2026-11-21). Spec: `docs/FEATURES/FAST_READ.md`. |

Android status for the same features lives in the SeeLess repo, `docs/MASTER_PLAN.md` (§ "Status by feature"). Windows follows mac; see the TransPeek-Windows repo.

## 4. Open items (working queue: `TASK_QUEUE.md`)

- Timer fallback for highlight (Manh 2026-12-04, after v0.1.17 — present a frame before building): the Windows two-layer design as a FALLBACK, not a replacement.
- Dictionary in-panel (planned UX spec, `docs/RESEARCH/dictionary-in-panel/report.md`): hide center + Back; build only when Manh says so.
- Fullscreen Translator + Circle to Search (planned, spec only, `docs/RESEARCH/screenshot-capture/report.md` §7): frozen one-shot is free; live scroll & re-translate is Pro (flag-gated, one-time purchase). Build only when Manh says so; the APK teardown still needs the Xiaomi file from Manh.
- Grammar checker (researched, `docs/RESEARCH/grammar-checker/report.md`): Harper engine, English only; Manh has not decided.
- QR/barcode scan (researched, `docs/RESEARCH/qr-barcode-scan/report.md`): Manh has not decided.
- M4 (ElevenLabs + VieNeu) and M5 (notarize, Sparkle).
- Short-word voice edge cases — confirm by live test.

Note: `docs/TASK_QUEUE.md` is partly stale — its in-progress / waiting sections still say CI341 / v0.1.11 (2026-11-22), while its deferred list is newer (timer fallback, 2026-12-04). It needs a catch-up pass; this plan does not replace it.

## Links

- [Work in progress / waiting](TASK_QUEUE.md)
- [Project state](PROJECT_STATE.md)
- [Daily change log](CHANGELOG.md)
- [Architecture](ARCHITECTURE.md)
- [UX index](UI_DESIGN.md)
