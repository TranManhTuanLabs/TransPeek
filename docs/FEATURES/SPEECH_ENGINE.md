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

Document Status: Living Spec. Last Reviewed: 2026-12-21. Source Verification:
skeleton verified against this branch; model wiring not yet built.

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
- Skeleton this round: engine protocol, voice catalogue, Pro gate, tests.
  Not built yet: model download, synthesis wiring, voice picker UI,
  word-timing/highlight integration. Manh listens to mixed
  Vietnamese–English samples before the default voice is settled.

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

### UX placement (planned, not built)

- Voice picker lives with the existing TTS voice settings, grouped by
  region; locked behind the Pro gate until Pro unlocks.
- Settings → local engine row: model version, download state, check-new
  and official link. No picker or row ships in the skeleton round.

## Liên kết

- [Speech Player](SPEECH_PLAYER.md)
- [Kiến trúc](../ARCHITECTURE.md)
- [Tổng quan UX](../UI/UX_DESIGN/APP_UX_OVERVIEW.md)
