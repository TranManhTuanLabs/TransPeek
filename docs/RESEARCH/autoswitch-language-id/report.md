# Auto-Switch Language Identification — fastText Evidence Source

- Date: 2026-12-14
- Status: **decided 15/12/2026 — option 1, spike fastText on Windows
  first.** Order Manh chốt: Windows spike measures fastText quality;
  Mac measures with the real `reading.log`; wherever native evidence
  loses, the same evidence source is ported there. Packaging:
  **download the model on demand, like OCR language data** — not
  bundled. Self-training is fallback only. When the spike is built and
  live-tested stable, the confirmed design moves into the feature doc
  (`docs/FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md`) and this report stays as
  evidence.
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

## 7. Decision — made 15/12/2026

- **Option 1 chosen — spike fastText on the Windows branch first**
  (replace the hand-added list, capped evidence, rescore the
  company-log passages against the current approach, report numbers,
  then decide). Packaging chốt the same night: **download the model on
  demand, like OCR language data**, not bundled — so the app does not
  redistribute the CC BY-SA weights.
- Option 2 (research self-training a clean-license model first) is
  **fallback only**, if the spike loses on quality or the license
  packaging proves unacceptable.
- Order across platforms: Windows spike measures fastText quality;
  Mac measures with the real `reading.log` (build #492 test); Android
  uses ML Kit first. Wherever native evidence loses, the same fastText
  evidence source is ported there. No platform collects exception words.

History: recommendation recorded 14/12/2026 was option 1, because the
spike only measures and does not commit the license. Manh tapped
option 1 by mistake and explicitly un-decided it the same evening; the
Windows chat was told to stand down. He decided for real on
15/12/2026 01:22 and said "Triển khai".

## 8. TTS-service collection check (done 14/12/2026)

Manh's GitHub stars list `tts-service` now holds 15 repos. Full per-repo
findings: VM-local `workspace/research_notes/tts-service-switch-check-20261214/report.md`
(README/docs read 14/12/2026; nothing cloned or built).

**Headline:** nobody in the list switches OS-style voices per word the way
TransPeek's free path must. Three mechanisms for mixed-language text
exist, and each validates a piece of the current design:

1. **Detect segments, route each to its language front-end.**
   NekoSpeak (Android, offline) is the only true automatic voice switcher:
   split by script first, language identification for shared-script
   (Latin) runs, switch only at punctuation or sufficiently evidenced
   word boundaries, **never guess short ambiguous words one by one**,
   remembered voice per language, same-speaker preference across
   languages (Supertonic presets). Its routing contract is worth copying
   as a checklist; its approach is coarser than TransPeek's sequence
   scoring (it refuses word-level decisions). GPT-SoVITS detects per
   segment (fast-langdetect + split-lang) and mixes phonemes into one
   cloned voice, but has no Vietnamese. VieNeu-TTS + sea-g2p detects
   English spans in the frontend, auto-tags `<en>…</en>`, one phoneme
   stream, one voice; Apache-2.0 including v3 Turbo weights, CPU
   RTF ≈ 0.5, Windows/macOS, no word timestamps, no Android yet.
2. **Train the switching away.** KorvaTTS: one 99M-param model, one
   `lang="vi"` tag per utterance, English words inside Vietnamese
   sentences read naturally because code-switching was in the training
   data — zero detection logic. ONNX CPU real-time, **Apache-2.0 code and
   weights** (cleanest in the list). Young project, code-switch dataset
   not public, plain-English quality unguaranteed, no word timing.
3. **One multilingual voice, language per utterance** (Supertonic via
   sherpa-onnx — 31 languages incl. Vietnamese, same speaker, caller
   picks `--lang`/`--sid` per segment; VoxCPM2 infers language from text
   but intra-sentence code-switching is **not documented** — must be
   tested, not assumed; HayaiTTS routes by locale only; VoiceStudio
   selects language manually; podcastfy picks whole-output language).
   Multilingual per utterance does not mean code-switching inside a
   sentence — this becomes an acceptance criterion for any BYOK provider:
   feed it Vietnamese sentences with embedded English words.

**Lessons for TransPeek:**

- Free local path: nothing replaces sequence scoring/Viterbi for an
  arbitrary language pair. Other projects avoid per-word detection by
  segmenting, routing by locale, or training it away. NekoSpeak,
  GPT-SoVITS, and sea-g2p all confirm the solution shape: span-level
  decisions, switch penalty, no guessing short ambiguous words, manual
  override escape hatch.
- Pro path: KorvaTTS/VieNeu prove the "one voice auto-switches"
  experience can be **local with a clean license**, not necessarily cloud
  BYOK. **Manh decided 15/12/2026: this local one-voice experience is
  Pro-only.** Before integrating or downloading anything, he listens
  first: Muse generates sample audio from his mixed VI–EN passages on
  the VM and sends the audio; he installs nothing. The voice list
  itself is nearly free in size once an engine is integrated (KorvaTTS
  voice styles ~0.3 MB each), so keep all voices but pick the default
  by ear. Mac/Android get fastText only if logs prove the native
  evidence source (NLLanguageRecognizer / ML Kit) is the bottleneck;
  self-training a model is only a fallback if the fastText spike loses
  or its license packaging is unacceptable.
- Word timing is the weak point everywhere: no repo exposes native
  per-word TTS timestamps; workarounds are forced alignment (WhisperX /
  stable-ts, which need a declared language — meaningless for mixed text)
  or duration estimation. Highlight sync stays TransPeek's own problem
  on every path.
- License trap repeats: clean code, non-commercial weights (v-tts,
  ViFastTts bundled voice, VoiceStudio's default OmniVoice, NekoSpeak's
  Phonon/Reverb). Selling Pro requires checking weights per model, not
  just code. CloneTTS has no license at all (pattern reference only:
  mixed ZH+EN in one cloned voice + BYOK with local fallback).

Not verified: real quality of KorvaTTS/VieNeu on Manh's samples (needs a
listening test); Supertonic OpenRAIL terms for selling;
`haocse/VietVoice-TTS` owner not found (a fork was read instead).
NekoSpeak's LID is now verified from source (`SelectedTextReader.kt`):
**Google ML Kit Language Identification**, not a self-trained model.
Per Google's docs, the bundled variant adds ~900 KB to the app, the
unbundled Play Services variant ~200 KB plus a first-use model download;
`identifyPossibleLanguages()` returns languages with confidences — the
same "top hypotheses" evidence shape Mac gets from
`NLLanguageRecognizer`. Implication: Android/SeeLess already has a light
native evidence source like Mac, with no fastText license question; only
Windows lacks a native equivalent, so the spike/self-train decision is
unchanged.

**Local weight (checked 14/12/2026, Hugging Face file sizes):** both are
hundreds of MB — heavier than the whole TransPeek app today (~130–160 MB
Windows zip), so download-on-demand would be the packaging route, not
bundling. KorvaTTS ONNX set ≈ **397 MB** (vector estimator 257 MB, vocoder
101 MB, text encoder 36 MB, duration predictor 4 MB) + ~0.3 MB per voice
style, 419 MB total repo; 0 downloads / 9 likes on Hugging Face — very
young. VieNeu v3 Turbo:
ONNX fp32 core ≈ **455 MB** (backbone 415 MB + acoustic 14 MB + heads
26 MB; +43 MB denoiser, +28 MB speaker encoder for cloning), ONNX int8
core ≈ **163 MB** — but int8 needs a VNNI-capable CPU (AVX-512 VNNI or
AVX-VNNI); on older CPUs it can produce distorted audio and takes ~14 s
to load, so int8 is not a safe default for every machine and older
hardware falls back to the ~455 MB fp32 set. GGUF q8_0 188 MB; v3 Nano
is a 282 MB download with weaker English. CPU speed is fine on a mid-range machine: VieNeu Turbo
RTF 0.62 fp32 / 0.37 int8 on a 12th-gen Core i5 (faster than real-time),
Nano RTF 0.11–0.22. Supertonic 3 (the same-speaker multilingual preset
family) is a 401 MB download in NekoSpeak.

**Addendum — Voicebox (jamiepine/voicebox, checked 15/12/2026 at Manh's
request):** a polished local-first AI voice studio (Tauri/Rust, code MIT,
binaries bundle GPL-3.0 components) with 9 TTS engines switchable per
generation (Qwen3-TTS 0.6B/1.7B, Qwen CustomVoice/VoiceDesign, LuxTTS,
Chatterbox Multilingual/Turbo, TADA 1B/3B, Kokoro 82M, OmniVoice), voice
cloning/design, Whisper/Parakeet dictation, MCP agent voice, and an
OpenAI-compatible API. For TransPeek's question it teaches nothing about
switching: no per-word language detection, no mixed-language/code-switch
handling documented, no TTS word timestamps (only Parakeet STT word
times), and **Vietnamese is not mentioned anywhere in the README** (23
languages via Chatterbox, 10 via Qwen — neither list includes Vietnamese
in what is shown). Engines are 0.6B–3B params, GPU-oriented
(MLX/Metal/CUDA) — heavier than KorvaTTS/VieNeu. What is worth copying:
the multi-engine abstraction with per-generation engine choice,
download-on-demand models, and especially its license table discipline —
code license vs weights license separated with an explicit commercial-use
column (OmniVoice CC-BY-NC flagged non-commercial, TADA under Llama 3.2
Community License, the rest Apache-2.0/MIT). Even a studio this complete
does not solve per-word switching or highlight timing.

## 9. Consolidated design — how voice switching is built (in progress)

Written 15/12/2026 so this file alone is enough to brief any future
developer or AI on the whole approach: problem, architecture, evidence
sources, rules, order, status, and what was rejected and why.

### 9.1 Problem

Free local voices (Windows/macOS/Android system TTS) each speak exactly
one language. Real text mixes languages inside one sentence, typically
Vietnamese with embedded English words (*quality*, *match*, *max*).
The app must decide, for every word, which language voice reads it,
then group consecutive same-language words into segments, one utterance
per segment. Short words are genuinely ambiguous (*hay*, *tra*, *con*
are Vietnamese; *bro*, *max* are English; both sets look alike), so
per-word guessing in isolation cannot be made reliable. No operating
system offers a multilingual local voice, and no open-source project
found (15-repo `tts-service` sweep + Voicebox, §8) switches OS voices
per word — this layer is TransPeek's own.

### 9.2 Architecture — evidence, sequence scoring, Viterbi

Never decide a word alone. The pipeline is:

1. **Candidates.** The language set is English + system language +
   explicit source/target when known, deduplicated. Languages with an
   installed voice split into *core* (preferred) and *extra*; core
   beats extra on ties. English is the fallback, never hardcoded as
   the only language.
2. **Evidence per word.** Every candidate language gets an evidence
   score for each word from several independent sources (§9.3). No
   single source decides.
3. **Sequence scoring (Viterbi).** Choose the language path for the
   whole sentence/paragraph that maximises total evidence minus a
   switch penalty per language change. Context therefore rescues
   ambiguous short words: a lone *max* inside an English run stays
   English; *vinh danh* inside Vietnamese stays Vietnamese.
4. **Segments.** Consecutive same-language words form one segment and
   one utterance with that language's voice. There is **no minimum
   segment length** (the old minimum-two-words rule was removed — it
   forced single embedded English words into the Vietnamese voice).
5. **Logging.** Every decision logs candidates, core/extra, evidence,
   margin, segment ranges and per-word evidence on one millisecond
   timeline with the highlight events and the running app version
   (Mac `reading.log`, Windows `onpage-spike.log`), so a sent log file
   replaces judging by ear/eye.

The old per-word rule set is kept only as baseline/rollback behind a
flag until the sequence path is proven live.

### 9.3 Evidence sources, per platform

| Source | What it contributes | Platforms |
| --- | --- | --- |
| Script/diacritic evidence | A word with Vietnamese diacritics or a non-Latin script is decisive for its language; this must override statistical sources | all |
| Word-shape evidence tables | Hand-built character-pattern scoring (core vs extra tables ported Windows → Mac) | Windows, Mac |
| Native detector top hypotheses | `NLLanguageRecognizer` (Mac) / Google ML Kit Language Identification (Android) return ranked languages with confidences — light, native, no license question | Mac, Android |
| fastText lid.176 (spike) | Character n-gram model, 176 languages, 917 KB compressed; recognises unseen words by letter patterns (*qua*, *ali*, *ity* in *quality*). Used only as **one capped evidence source**, never alone: alone it errs in reverse on short Vietnamese words (*vinh*, *danh*, *cảm*, *thấy*) | Windows first; port only where native evidence loses |

Rules that keep the combination honest:

- **No exception word lists, ever.** Hand-adding misread words
  (Windows build #419) never ends, covers one language, and is
  explicitly rejected. If a word is wrong, fix the evidence or the
  scoring, not the dictionary.
- **Cap every statistical source** so no model can outvote diacritic
  evidence plus context.
- **Switch penalty** prevents flip-flopping on alternating short
  words; tune it from logs, not by feel.
- **Constants are shared across platforms** (same scoring tables and
  Viterbi constants on Windows and Mac) and live in code
  (`WordEvidenceScorer` and the sequence scorer); this doc records the
  design, code records the numbers. Android copies the settled
  constants once, after Windows/Mac measurement.

### 9.4 Packaging and license

- fastText lid.176 weights are CC BY-SA 3.0: commercial use allowed,
  selling Pro is not blocked, obligations attach to the model file
  only. **Chosen packaging: download the model on demand, like OCR
  language data — never bundled** — so the app does not redistribute
  the weights. No model downloaded yet means fall back to the previous
  evidence path, never an error.
- Inference is pure in-app code (C# on Windows), no external library;
  the quantized model is converted offline to a simple weight table if
  needed, with unit tests pinned to reference numbers, green on the
  Linux Core project before any push.
- Self-training a clean-license character n-gram model from public
  Wikipedia is **fallback only** — if the spike loses on quality or
  the license packaging proves unacceptable. Not parallel work.
- General lesson (§8): clean code does not mean clean weights. Check
  weights license per model before selling anything; keep a
  Voicebox-style table (code license vs weights license, commercial
  column) when packaging Pro.

### 9.5 Implementation order and status (15/12/2026)

1. **Windows spike first** — branch `feature/fasttext-evidence-spike`:
   fastText as capped evidence inside the existing Viterbi, rescore
   the company-log passages (*quality, gratitude, envy, fame, match,
   max, honestly, optimize, vinh danh*) against the current approach,
   report numbers. Branch only; merge only after CI green + Manh's
   live test.
2. **Mac measures with the real log** — sequence-scored build #492
   (branch `feature/autoswitch-candidate-set`, checkpoint
   `v0.1.18.489-saved` kept for rollback) awaits Manh's live sample
   test and `reading.log`. The log decides whether native evidence
   suffices or fastText is ported to Mac too.
3. **Android waits** — ML Kit is its native evidence source, but
   SeeLess auto-switch starts only after Windows numbers and the Mac
   log settle the constants, so Android is built once with final
   numbers. (Also SeeLess has a dictionary/topbar batch queued first,
   and Manh is the only live tester.)
4. **Port rule:** wherever native evidence measurably loses, port the
   same fastText evidence source there. No platform collects words.

### 9.6 Pro direction — one voice that switches itself

Separate from the free OS-voice path: a single multilingual model
reads mixed text in one voice with no segmentation. Decided
15/12/2026: **this experience is Pro-only.**

- **Local option (new):** KorvaTTS (~397 MB ONNX, Apache-2.0 code and
  weights) and VieNeu-TTS v3 Turbo (~455 MB fp32 / ~163 MB int8 with
  VNNI caveat, Apache-2.0) prove it runs on-device, license-clean.
  Packaging would be download-on-demand. Before integrating anything,
  Manh listens first: sample audio generated from his mixed VI–EN
  passages, he installs nothing. Keep the full voice list (nearly
  free in size), pick the default voice by ear.
- **Cloud option:** BYOK multilingual voices (Azure multilingual
  neural, ElevenLabs Multilingual; Speechify Simba with caveats).
  Real word timing is a bonus where offered.
- **Acceptance criterion for any model/provider:** "multilingual"
  does not mean intra-sentence code-switching. It must read a
  Vietnamese sentence with embedded English words correctly before it
  is adopted (VoxCPM2 and similar are unproven until tested).
- **Word timing is weak everywhere** — no repo exposes native
  per-word TTS timestamps. Highlight sync (timer + re-sync at segment
  ends) remains TransPeek's own layer on every path.

### 9.7 Rejected, and why

- Hand-added exception word lists — endless, single-language (§9.3).
- Per-word rules without sequence context — short alternating words
  kept breaking; research found sequence labelling/Viterbi.
- Minimum two-word segments — forced embedded single words into the
  wrong voice.
- Bundling the fastText model — redistributes CC BY-SA weights;
  download-on-demand avoids it.
- Adding fastText to all platforms at once — guessing; measure native
  evidence first, port only where it loses.
- Self-training first — slower, quality unproven; fallback only.
- Copying NekoSpeak wholesale — its span-level switching validates the
  shape but is coarser (refuses word-level decisions); TransPeek needs
  word-level for embedded English.

## Links

- Feature doc (design home, branch `feature/autoswitch-candidate-set`):
  `docs/FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md`
- Related research: `../avspeechsynthesizer-voice-switch/`,
  `../tts-speechify-naturalreader/`
- fastText language identification:
  https://fasttext.cc/docs/en/language-identification.html
