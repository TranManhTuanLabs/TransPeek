# Speech Engine (bản nháp)

> Trạng thái: **bản nháp** — mô tả engine TTS mac. Spec UX: `docs/UI/UX_DESIGN/`.

## 1. Hướng đã chốt

- **TTS là tính năng chính để NGHE text** thay vì đọc bằng mắt (cùng với dịch/tra từ).
- **M2 (TTS) tách riêng** — làm mới trên main hiện tại khi tới lúc (nhánh
  `m2-m3-tts-ocr` đã xoá 17/11, PR #1 đóng không merge; code cũ xem lại được qua diff
  của PR đóng để tham khảo).
- **KHÔNG dùng Edge TTS** (đã quyết không dùng).
- **Speed audio gộp vào WPM (Manh 2026-11-23, làm sau):** sau này chỉ còn 1 control tốc độ đọc — slider Speed 0.6x–4x (key `ttsSpeechRate`) sẽ gộp vào WPM, không để 2 slider riêng. Chi tiết + bảng quy đổi: `FEATURES/FAST_READ.md` §10.
- **M4: ElevenLabs + VieNeu.** ElevenLabs = cloud REST, key của user, trả theo ký tự.
  VieNeu: see §3 (local engine module, Manh 2026-12-21 — supersedes the older
  external-localhost-server idea; v4 only via the vieneu.io API, not taken).
- **TTS v1 chỉ EN + VI**, làm SAU CÙNG (trong M2).

## 2. Giọng hệ thống

- Giọng hệ thống macOS (nền tảng `AVSpeechSynthesizer` / Speech framework).
- TTS v1: EN + VI. Ngôn ngữ khác thêm sau.

## 3. Local TTS engine module (Manh 2026-12-21, branch `feature/tts-local-engine`)

Document Status: Living Spec. Last Reviewed: 2026-12-23. Source Verification:
skeleton + Settings voice preview + Read/Speak wiring via local server on this branch; in-app synthesis not yet built.

### Module boundary (spec)

- Separate module, own folder `Sources/LocalTTS/`, light connection to the
  rest of the app: Read/Speak keep using the system-voice path unchanged
  until the local engine is wired in behind the same surfaces.
- One common engine interface (`LocalTTSEngine`): VieNeu is the first
  engine, later models plug into the same interface without changing
  Read/Speak. Voice catalogue data (`LocalTTSVoice`: name, region, sex,
  character) is shared shape, per-engine roster.
- **Pro flag from the start** (`LocalTTSFeatureGate`, locked/off by
  default): free keeps the full system voices; local one-voice reading
  (one voice across Vietnamese–English code-switching) and voice choice
  are Pro. Free is never crippled to force the upgrade.
- **Model downloaded on demand, never bundled.** Settings shows the
  pinned model/SDK version, a check-for-new-version action (display
  only) and a link to the official page, per the embedded-component
  rule. No in-app download of executable code; model updates ride with
  app releases.
- Skeleton: engine protocol, voice catalogue, Pro gate, tests.
- Settings voice preview (Manh 2026-12-21): hear every preset read one
  fixed mixed sample and settle the default by ear before synthesis
  wiring. Route comparison below; preview ships generated sample
  audio, clearly labelled preview, never faked as synthesis.
  Not built yet: in-app model download/synthesis, word timing,
  word-timing/highlight integration.

### VieNeu v3 Turbo facts (verified 2026-12-21, official model card)

Source: Hugging Face `pnnbao-ump/VieNeu-TTS-v3-Turbo`, SDK 3.7.1.

- **23 preset voices** across North/Central/South, both sexes, characters
  Natural/News/Storytelling; upstream default **Minh Quân**.
- **Apache-2.0 covers the model and the preset-voice assets**; commercial
  use allowed, no extra licence or fee; keep the licence notice and
  attribution. The card states the speakers behind the preset voices
  consented to AI training and synthetic speech generation.
- Manh's decision (2026-12-21): ship the whole 23-voice list, temporary
  default Minh Quân, change the default after listening.
- Traps, do not cross:
  - The **v2 voice pack (`voices.json`) is CC BY-NC** — never use it.
    Only `voices_v3_turbo.json` (v3) is Apache-2.0.
  - The **vieneu.io library (hundreds of voices) and v4 are proprietary**
    — not taken. Only the 23 open preset voices.
  - **Pin the SDK/model version**: the roster changes between versions
    (3.3.0 shipped 20 voices, 3.7.1 ships 23); roster updates ride with
    app releases.
  - **Nano is a separate roster** for Android (SeeLess/VoiceHub): check
    it separately, never infer it from Turbo.

### Synthesis routes compared (researched 2026-12-21)

1. **In-app ONNX Runtime + ported phonemizer** — the full engine.
   Official assets: `onnx_int8/` about 165 MB (backbone int8, acoustic,
   prefill/decode-step, heads) versus fp32 `onnx/` about 456 MB; plus
   the MOSS-Audio-Tokenizer-Nano codec and the sea-g2p phonemizer
   (Rust, dictionary about 50 MB, version must match the engine or
   audio says wrong words silently). ONNX Runtime has an official
   Swift package (universal, Apple Silicon + Intel, CoreML execution
   provider optional; CPU provider is the safe default). But the
   decode loop (prefill → per-frame decode → acoustic heads → codec)
   and sea-g2p must be ported from the Python SDK: heavy, multi-round
   work, model download on demand pinned by version + SHA-256, about
   215 MB+ before codec. Right long-term route, wrong first step
   just to hear voices. Sandbox/App Store: downloaded model data is
   fine, no executable download; ONNX Runtime ships in the bundle.
2. **External local server** (Rapid-MLX pattern) — chosen for Speak
   wiring on this branch (Manh 2026-12-21: branch work is no-risk,
   connect it so it can be tested). `VieNeuTTSProvider` implements
   the existing `TTSProvider` plugin and calls the user's local
   VieNeu server (`POST /v1/audio/speech`, OpenAI-compatible, default
   `http://localhost:8000/v1`): clone `pnnbao97/VieNeu-TTS`,
   `uv sync`, `uv run python -m apps.openai_speech`. Selectable in
   Settings → Service, so every surface that speaks through the
   coordinator uses it: hover-icon click Read/Speak, panel Read
   Lite/Full, background on-page Speak, panel speakers. One shared
   voice selection (the Settings preview picker). Auto-switch
   segments are read by the one chosen voice, sentence chunk by
   sentence chunk; highlight follows per sentence, not per word,
   because the engine reports no word timing. Reminder speech also
   follows the selected provider; the Reminder vs Read speaker keys
   and defaults are unchanged. System voices stay default/fallback,
   a stopped server gives a clean named error. The Paid features
   test toggle (`PaidFeaturesTest.isUnlockedForTesting`, Manh
   2026-12-23) replaces the branch dev/preview unlock: ON tests
   local-voice Speak/Read as paid, OFF is the free experience and
   synthesis is refused with a clean named error; preview listening
   stays available while locked. Remove or hide the test card
   before a public paid release unless Manh explicitly keeps it. Not the final product shape:
   route 1 replaces the server call behind the same provider.
   Engine status (Manh 2026-12-21, relayed from Windows): shared
   states **Not installed / Downloading % / Done / Error + retry**.
   Mac downloads no model yet, so the honest Mac mapping is server
   state in Settings → Local voice (Pro): **Not installed** (server
   unreachable), **Checking**, **Ready (Done)** with the model the
   server reports from `GET /v1/models`, **Error** with the HTTP
   code; **Retry** re-checks the endpoint. No download percentage
   is shown where no download exists; true **Downloading %**
   arrives with route 1's in-app model download, same states.
3. **Preview-only generated sample audio** — chosen for now. Samples
   generated offline once with the pinned SDK 3.7.1, one fixed mixed
   Vietnamese–English sentence per preset voice, compressed and
   carried in the LocalTTS module, labelled preview in the UI.
   Zero install for Manh, honest about not being synthesis, and it
   does not block route 1 later: picker, catalogue and gate are the
   same surfaces the real engine will use. Sample audio is removed
   when in-app synthesis lands. Licence: Apache-2.0 covers preset
   voices and generated audio; attribution kept in this doc and the
   module header.

Decision still needed from Manh after listening/testing: settle the
default voice, and confirm route 1 as the full in-app synthesis path
(model size about 215 MB+ download, Intel CPU speed unverified,
sea-g2p Rust port, decode-loop port from the 625-line Python ONNX
engine) before that wiring. Exact blocker for doing route 1 in this
round: it is a multi-round port, not a branch-evening task; the
server route gives real Speak testing now without faking synthesis.

### UX placement (preview built on this branch)

- Settings → Audio/TTS, new section **Local voice (Pro)** directly
  under Service: voice picker (23 voices grouped North/Central/South,
  temporary default Minh Quân), Play/Stop sample button, the fixed
  sample sentence shown, an engine status row (Not installed /
  Checking / Ready (Done) with reported model / Error, Retry button
  re-checking the local server), and a status line (preview clips
  bundled, VieNeu v3 Turbo SDK version, Read/Speak via the local
  server when VieNeu Local is selected in Service).
- Preview listening is allowed while locked so voices can be judged.
  Speak use is Pro in product; the Paid features test toggle opens
  it for Manh's test (ON) or keeps the free experience (OFF). The
  picker choice is also the Speak voice.
- Later, same section gains true model download state (Downloading %),
  check-new and official link when route 1 lands.

## 4. Audio settings order and Developer card (Manh 2026-12-23)

- Spec: Audio tab order is Service, Local voice (Pro), Preferences, System voices, Test,
  Highlight colors, Developer / Testing. "System voices" replaces
  "Voices (EN / VI)" because local and cloud voices will be their own
  sections later. Test sits immediately below the voice sections and
  plays with the selected service, voice, rate and language, so it is
  not part of System voices alone.
- UX: Developer / Testing is a separate component
  (`DeveloperSettingsView`) embedded below the Highlight colors
  section, under the "Hide highlights while scrolling" toggle and its
  description. Moving it to the end of the About tab later is a
  one-line move. Toggle "Paid features (test)", remembered, default
  OFF; description is fixed in both ON and OFF states: "Turn on to
  test paid features as if they were unlocked. Turn off to test the
  free experience. This switch is for testing only."
- Gate: paid-feature checks read `PaidFeaturesTest.isUnlockedForTesting`
  during testing; remove or hide the card before a public paid release
  unless Manh explicitly keeps it.

## Liên kết

- [Speech Player](SPEECH_PLAYER.md)
- [Kiến trúc](../ARCHITECTURE.md)
- [Tổng quan UX](../UI/UX_DESIGN/APP_UX_OVERVIEW.md)
