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

## 3. Local TTS engine module (Manh 2026-12-21; Nano route 2026-12-26)

Document Status: Living Spec. Last Reviewed: 2026-12-26. Source Verification:
VieNeu Nano in-app wiring on `feature/tts-local-engine`; live test pending.

### Spec

- Separate module `Sources/LocalTTS/` plus native bridge
  `Native/VieNeuNative/`; Read/Speak keep the existing provider, player,
  pause/stop and sentence-highlight path.
- **VieNeu v3 Nano like Windows** (Manh 2026-12-26): 11 voices, default
  **Hữu Quân**, only Hữu Quân + Mỹ Duyên enabled for Speak/Read; the other
  9 are preview-only and never save as the Speak voice. Turbo/server route
  is removed from the user path; Turbo may return later as a quality tier.
- Pipeline: sea-g2p phonemize → text_encoder → duration_predictor →
  vector_estimator Euler 16 + CFG 3 → codec_decoder, 24 kHz WAV.
  Highlight is per sentence; next sentence prefetches during playback.
- **Engines bundled and signed in the app:** ONNX Runtime 1.23.2
  universal2 (last official universal macOS package) and sea-g2p 0.13.0
  built universal from pinned commit `3c5acd8`. Build scripts fetch/build,
  verify architecture, embed in `Contents/Frameworks`, sign nested engines
  and ship licence notices. No executable code downloads at runtime.
- **Only model/data downloads on demand** (~350 MB): four ONNX graphs,
  config, constants, voices and `sea_g2p.bin`, pinned revision + exact size
  + SHA-256 (Git blob SHA-1 for small non-LFS files), `.part` files,
  retry/resume-by-file, hash verification before engine load. Speak and
  preview never auto-download; missing model falls back to system voice.
- Settings shows Not installed / Downloading % / Ready (Done) / Error,
  Download/Remove, model + engine versions and the official model link.
  Preview before download uses the official online sample; after download
  every catalogue voice previews by local synthesis.
- Paid gate unchanged: preview listening is available while locked;
  Speak/Read require Pro or the Paid features test toggle. Free keeps full
  system voices.
- Licence: VieNeu Nano + sea-g2p Apache-2.0; ONNX Runtime MIT with notices.
  Never use the v2 CC BY-NC voice pack or proprietary vieneu.io/v4 assets.
  Dictionary provenance remains a store-release legal check.

### UX placement

- Settings → Audio: Service, Local voice (Pro), Preferences, System
  voices, Test, Highlight colors, Developer / Testing.
- Local voice picker lists all 11 voices, preview-only labelled; Play/Stop
  sample, model status/download/remove, version + official link.
- Selecting VieNeu Local in Service wires hover-icon Read/Speak, panel
  Read Lite/Full, background on-page Speak and panel speakers through the
  existing coordinator/player. Rate applies to playback; stop invalidates
  in-flight synthesis so paused/stopped reads do not continue.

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
