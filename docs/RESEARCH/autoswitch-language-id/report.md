# Auto-Switch Language Identification — fastText Evidence Source (Planned)

- Date: 2026-12-14
- Status: **planned, decision pending.** Manh has not yet chosen between
  (1) spiking fastText on the Windows branch first, or (2) researching a
  self-trained clean-license model first. Nothing here is implemented.
  When the chosen path is built and live-tested stable, the confirmed design
  moves into the feature doc (`docs/FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md`)
  and this report stays as evidence.
- Sources: Windows company logs (builds #415–#420) and the fastText check in
  `workspace/proactivity/fasttext-spike-check/README.md` (VM-local);
  fastText language-identification page (model + license); discussion in the
  PLAN chat, 14/12/2026.

## 1. Problem: the hand-added word list does not scale

Windows build #419 patched wrong-voice words from the company log
(*Quality, Gratitude, Envy, fame, match, max* read with the Vietnamese
voice; "vinh danh" pulled to English next to *celebrity*) by adding those
words to an English list. Manh rejected this approach on 14/12/2026: it is
patchwork — every new word needs another manual addition, it only ever
covers English, and it is never truly correct for all words or languages.
The list in #419/#420 is temporary and is to be removed by whatever
replaces it.

## 2. Current system, and why Mac has no hand-added list

Both platforms run sequence scoring: every word gets evidence scores per
candidate language, Viterbi picks the best language path for the
sentence/paragraph (switch cost per voice change, core languages preferred
over extra installed-voice languages). This part is proven in the company
logs and stays.

The evidence sources differ by platform:

- **Windows:** hand-built evidence tables (script, Vietnamese tone marks,
  diacritic signatures, common-word lists, suffixes) plus the temporary
  hand-added exception list. Windows has no built-in per-word language
  identification model to call.
- **Mac:** the same evidence tables (ported) **plus Apple's
  `NLLanguageRecognizer` top hypotheses** for words of 4+ letters. Apple
  ships a statistical language model in the OS, so Mac already has the
  kind of evidence source Windows is missing — that is why Mac never
  needed hand-added exception words.

Mac is **not** error-free: short words still mis-switch (*hay, tra, con*
can read English; *bro, Max, Match* are inconsistent). Mac build #492
(sequence-scored port) is still waiting for Manh's live test, so Mac errors
have not been reported word-by-word the way Windows company-log errors
were. If the fastText path wins on Windows, Mac ports the same evidence
source; Mac does not start collecting words either.

## 3. Proposal: fastText as one capped evidence source (supplement, not replacement)

The industry-standard approach to language identification is a statistical
character n-gram model, not a dictionary: each language has a spelling
fingerprint (English *th, ing, tion, qu*; undiacritized Vietnamese *ng,
nh, tr, ch*), learned from large corpora, so unseen words are still
recognized. fastText lid.176 (Meta, 176 languages, 917 KB compressed) is
the ready-made model; Google CLD3 and langid.py work the same way.

**How it would plug in — supplement, not replacement:**

- The sequence scoring / Viterbi layer stays exactly as is. It owns
  context: priors, switch cost, segment choice.
- fastText replaces **only the hand-added exception list**, as one more
  per-word evidence source with a **capped score**, so it can tip a word
  but never override strong evidence.
- Diacritic/script evidence and Viterbi context stay, specifically to
  override fastText's known reverse errors (below).

**Measured on the company-log words** (comparing only the two candidates
English/Vietnamese, as the Viterbi does): *Quality, Gratitude, Envy,
fame, match, max, Honestly* all lean English clearly (log-ratio +2.1 to
+5.5); *optimize* is weak (+0.36). Used alone, the model errs the other
way on *vinh/danh* and short diacritized Vietnamese words (*cảm, thấy,
khá*) — hence the cap plus the kept evidence above. The model is trained
on sentences, so single short words are its weak spot; context is the
Viterbi's job, word recognition is the model's job.

## 4. Implementation risk and CI estimate

Main risk is inference correctness, not the idea: the quantized `.ftz`
format (product quantization + n-gram hashing) must be reproduced exactly
or scores silently drift. Mitigations planned before any push:

- Convert the model offline to a simple weight table and ship that, so the
  in-app inference is just embedding average + linear layer (pure C# on
  Windows, no external library). Note: converted weights are a derivative
  for license purposes (see §5) — fine for a spike, decided at packaging.
- Unit tests pinned to reference numbers (the company-log words above with
  their known log-ratios) must pass locally before pushing, so a wrong
  port fails on the VM, not in CI rounds.
- Branch only, old path kept behind a flag as fallback; main untouched
  until branch CI is green and Manh live-tests.

Estimate with those mitigations: 1 CI round to build + tests, then 1–2
live rounds to tune the evidence cap. The tuning rounds change a constant,
not error-prone code. Without offline verification first, this could burn
many rounds — that path is not taken.

## 5. License: CC BY-SA 3.0

The lid.176 models are distributed under Creative Commons
Attribution-ShareAlike 3.0 (trained on Wikipedia, Tatoeba, SETimes).
Mainstream reading, recorded for the packaging decision (not legal
advice):

- **Commercial use is allowed; selling Pro is not blocked.** The
  obligation attaches to the model file, not to the whole app. Whether the
  feature sits in free local voice or in Pro does not matter to the
  license.
- Bundling the model in the app = distributing the weights: attribution
  and license notice required; the model itself stays CC BY-SA and users
  may extract and redistribute it. Modified/converted weights must also be
  CC BY-SA.
- App code and Pro features remain ours, as long as the model is a
  separable, unmodified component.
- Clean alternatives if share-alike is unwanted at packaging time:
  download the model on demand instead of bundling (no weight
  distribution), GlotLID-V3 or CLD3 (Apache-2.0, no share-alike), or
  self-train a character n-gram model from public Wikipedia for the main
  ~40 languages.

A spike to measure quality does not lock in the license; the packaging
choice is made later with real numbers in hand.

## 6. Cloud multilingual voices (Pro direction, for contrast)

Cloud multilingual neural voices are one model that reads mixed-language
text in a single voice — no segmentation, no word list. Speechify Simba
3.5 speaks 48 languages per voice and handles mixed text, but an empty
`language` field falls back to the voice's locale and the docs advise
declaring the language (request-level routing, not guaranteed per-word
auto-switch). Azure multilingual neural does true auto-detection (77
languages) and accepts `<lang>` tags down to individual words.
ElevenLabs Multilingual auto-detects and keeps one voice identity across
languages.

Implication stands: local free voices (one language per OS voice) must
detect and switch in-app — the fastText evidence source is for this path.
Cloud Pro (BYOK) later sends the whole passage to a multilingual model
and needs no segmentation, with real word timing for highlight as a bonus.

## 7. Decision pending

- **Option 1 — spike fastText on the Windows branch first** (replace the
  hand-added list, capped evidence, rescore the company-log passages
  against the current approach, report numbers, then decide). License
  decided at packaging.
- **Option 2 — research self-training a clean-license model first.**
  Cleanest license from day one; slower, and quality is unproven.

Recommendation recorded 14/12/2026: option 1, because the spike only
measures and does not commit the license. Manh tapped option 1 by mistake
and explicitly un-decided it the same evening; the Windows chat was told
to stand down. Awaiting Manh's choice.

## 8. TTS-service collection check (in progress)

Manh asked to review his GitHub stars list `tts-service` for voice
switching / mixed-language handling worth learning from. Check started
14/12/2026; findings will be appended here and folded into the decision.

## Links

- Feature doc (design home, branch `feature/autoswitch-candidate-set`):
  `docs/FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md`
- Related research: `../avspeechsynthesizer-voice-switch/`,
  `../tts-speechify-naturalreader/`
- fastText language identification:
  https://fasttext.cc/docs/en/language-identification.html
