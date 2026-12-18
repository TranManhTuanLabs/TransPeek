# Decisions — TransPeek (mac)

Every locked decision, with the reason. New decisions append here;
nothing is removed, only superseded (note the date). Detail lives in
the linked doc — this file records *what* was decided and *why*, so a
settled question is not re-litigated. Architecture as it currently
stands: `ARCHITECTURE.md`. Hard-bug lessons: `TROUBLESHOOTING.md`.

## Direction

- **Translation/lookup first, OCR supports it; TTS is the other main
  feature** (Manh). Both share one float icon: **hover → translate,
  click → listen**. The panel stays a quick-peek panel, never a window.

## Stack

- **Swift 6, macOS 15.0+** (Apple Silicon + Intel), Tuist project.
  Windows is a separate native build: **C# + WinUI 3**. Mac leads on
  idea/design/feature/logic; Windows follows in native Windows terms.
- **No Rust rewrite, no Rust core (Manh, 2026-12-12):** the two
  strongest reasons: (1) the bridge libraries Rust would need for the
  OS APIs this app lives on (macOS Accessibility, Vision OCR,
  AVSpeechSynthesizer; Windows UI Automation, Windows.Media.Ocr,
  SpeechSynthesis) are incomplete, stale, or unmaintained — when Apple
  or Microsoft updates an API, the bridge breaks with it, and this app
  would own the repair; (2) Swift calling Apple APIs and C# calling
  Microsoft APIs is the official path, with full documentation and
  errors that are easy to look up, while routing through Rust only
  adds a fragile layer in the middle. Even a hybrid Rust core (pure
  logic only, native UI + OS calls) still adds an FFI bridge to
  maintain, and the heavy part of TransPeek is OS integration, not
  shared computation. Revisit only if the shared pure logic grows
  large and the two native implementations start diverging badly.
  Same reasoning already rejected Tauri on Windows (2026-11-07).
- **Native first, custom later:** check the native control/API first;
  build custom only when native is missing or not good enough, and
  tell Manh before building the custom workaround.

## Features

- **Translate:** Google Translate, 249 languages; flip target by the
  user's favorite — never hardcode the ENG–VIE pair.
- **OCR:** macOS Vision is primary; Tesseract fallback shipped
  (M3, PR #10, 2026-11-21, Apple Silicon only, 34 languages).
- **TTS:** system voices shipped (M2, PR #9, 2026-11-21), Read
  speaker, speaker law, word-sync temporarily free behind
  `ProGate.wordSyncEnabled`. Do NOT use Edge TTS. Cloud TTS
  (ElevenLabs + VieNeu, BYOK) is a later milestone, not started.
- **Fast Read / RSVP:** shipped — Style 1 Focus + Style 2 Basic,
  Full window + Lite panel + rest window, one shared `WordPlayer`
  engine. Model A was the practical direction; Model B was not built.
- **Two speakers, two sides (Manh, 2026-12-18):** Read speaker
  (Read Lite waiting screen in panel right + Read Lite + Full,
  one shared key syncing immediately on every already-open
  surface incl. mid-read, Manh 2026-12-19) and Reminder speaker (Focus & Rest card in
  panel left + Rest window + reminder-in-Lite, own key, default
  ON then remembered, no first-run inheritance) are separate, because a reminder is an
  alert and Read is content — one switch made the two needs fight.
  Reminder speed is preset-capped (150–500 WPM, voice 0.8x–1.5x);
  Try Now previews a reminder without touching the schedule.
  Spec: `FEATURES/FAST_READ.md` §10.1. Supersedes the 2026-11-23
  shared-toggle speaker law.
- **Panel:** design locked across mac + Windows (2026-11-16): default
  open size, minimum, output cap 260pt, auto-fit, snap-back. Detail:
  `UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md`.

## Architecture

- **One feature = one module/folder** (Manh, 2026-11-17): `FastRead/`,
  `BreakTimer/`, `Shortcuts/` (one shared view), thin tab shell, thin
  connections into shared code. Do not stuff new features into the
  translation panel code. Detail: `ARCHITECTURE.md` §5.
- **Working code stays untouched:** a stable, well-tested part is not
  edited directly to add a feature; connect a separate path and reuse
  the existing behaviour through its callback (Manh, 2026-11-21).

## Release and CI

- **Release is dispatch-only, Direction B:** ship exactly the
  Tests-green build for that commit; the release workflow does not
  re-test or rebuild. Apple Developer Program ($99/year) deferred;
  notarization kept as a backup.
- **Every code push builds the app; docs-only changes do not trigger
  CI** (the old `[build-app]` gate was removed 2026-11-18).

## Documentation

- **Doc roles, no dumping grounds (Manh, 2026-12-12):**
  `DECISIONS.md` (this file) records locked decisions and reasons,
  separate from `ARCHITECTURE.md`, which describes the system as it
  currently stands. `CHANGELOG.md` records only what changed, 1–2
  lines per entry. `TASK_QUEUE.md` holds only open work, items waiting
  on Manh, and deferred work — closed items are removed, not archived
  there. Raw test feedback and crash logs are not recorded in docs;
  only the lesson from a hard bug goes to `TROUBLESHOOTING.md`.

## Links

- [Architecture](ARCHITECTURE.md)
- [AI context](AI_CONTEXT.md)
- [Troubleshooting](TROUBLESHOOTING.md)
- [Structure map](STRUCTURE_MAP.md)
- [Working rules](AGENTS.md)
