# Troubleshooting — TransPeek (mac)

Lessons from hard bugs only, so the next AI does not repeat the same
investigation. This is not a bug log: a routine bug fixed in one try
gets a commit message and one `CHANGELOG.md` line, nothing here.
Raw test feedback and crash logs are never recorded in docs.

Add an entry only when a bug resisted 2–3 fix attempts, or the root
cause was non-obvious platform behaviour. Keep each entry short:
symptom, root cause, fix, evidence. Newest first.

## Entry format

```
## YYYY-MM-DD — Short symptom title

- **Symptom:** what was observed.
- **Root cause:** what actually caused it, with evidence.
- **Fix:** what resolved it (commit / PR if known).
- **Ruled out:** hypotheses already disproven, so they are not retried.
```

## 2026-12-31 — VieNeu reads “mắt” as “má” on macOS only

- **Symptom:** Tests #551, selected-text Speak in every app, both enabled
  voices (Hữu Quân and Mỹ Duyên): “mắt” sounded like “má” throughout the
  sentence. Windows read it correctly.
- **Root cause:** sea-g2p emits the final consonant as `t̪` — `t` plus
  U+032A combining dental — and the Nano vocab stores those as separate
  single-scalar tokens. The Mac encoder iterated Swift `Character`
  graphemes, so `t̪` was one unknown grapheme and the whole final
  consonant was dropped before inference. The model never received the
  `t`; this was an adapter tokenizer bug, not a VieNeu model or voice bug.
- **Fix:** iterate `unicodeScalars` in the VieNeu Nano adapter, matching
  the official VieNeu Python `encode_phones` code-point loop and the
  Windows result. Validate at load that non-special vocab keys are
  single-scalar; a future multi-scalar tokenizer must fail loudly and get
  longest-match tokenization instead of silently dropping phonemes.
- **Ruled out:** Edge text capture (reproduced from selected text in the
  Muse app), one bad voice (both voices failed), and a word-list patch
  (the same drop affects every combining-mark phoneme).
- **Evidence:** pinned Nano `config.json` vocab (`t` and U+032A as
  separate ids), official `v3nano.py` `encode_phones`, Windows C# encoder,
  and buudvh/FreeBook's own VieNeu rule that encoding must iterate
  `unicodeScalars`, never Swift `Character`s. FreeBook/MyBook are iOS apps
  without a root licence, so they are mechanism references only, not
  reusable Mac code.

## 2026-11-18 — Editing workflow YAML in the browser silently breaks indentation

- **Symptom:** a workflow edited in the GitHub web editor stopped
  running; no error was shown while editing.
- **Root cause:** the web editor shifted indentation (a `- name:` step
  ended up at 18 spaces instead of 6), making the YAML invalid.
- **Fix:** after every workflow edit in the browser, fetch the file
  back through the API and parse the YAML, checking the indentation
  of every `- name:` line, before calling it done.

## 2026-11-08 — CI-built unsigned app keeps stale permissions

- **Symptom:** Accessibility / Screen Recording permission granted to
  a CI-built app does not take effect, or stops working on the next
  build.
- **Root cause:** the app is self-signed, so macOS ties the grant to
  that exact binary; a new build is a different binary to TCC.
- **Fix:** quit the app fully and reopen it after granting permission;
  re-grant per build when testing a fresh CI artifact.

## Links

- [Decisions](DECISIONS.md)
- [Architecture](ARCHITECTURE.md)
- [Working rules](AGENTS.md)
- [Structure map](STRUCTURE_MAP.md)
