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
  VieNeu-TTS v3 Turbo on-device ~500–600MB, KHÔNG nhúng — chạy server local ngoài,
  app gọi localhost, làm theo kiểu nút tải engine ngoài; v4 chỉ qua API vieneu.io.
- **TTS v1 chỉ EN + VI**, làm SAU CÙNG (trong M2).

## 2. Giọng hệ thống

- Giọng hệ thống macOS (nền tảng `AVSpeechSynthesizer` / Speech framework).
- TTS v1: EN + VI. Ngôn ngữ khác thêm sau.

## Liên kết

- [Speech Player](SPEECH_PLAYER.md)
- [Kiến trúc](../ARCHITECTURE.md)
- [Tổng quan UX](../UI/UX_DESIGN/APP_UX_OVERVIEW.md)

## Auto Switch voice toggle (Manh 2026-12-24)

- Spec: Settings → Audio → System voices, below the Vietnamese voice picker and above Test, shows **Auto Switch voice**, default ON and free. ON keeps candidate-set voice switching in Read and Speak. OFF reads the whole unit with one voice for the selected language, with no mid-sentence switching, so misrecognition cannot make the English voice read Vietnamese words or vice versa.
- UX: fixed description under the toggle: “Turn off to read with one voice for the selected language, without switching voices mid-sentence.”

## Voice language rule (Manh 2026-12-26)

- Spec: text picked outside the panel (hover/select Speak and Read) always auto-detects its own language to choose the voice, independent of the panel input language; undetectable text falls back to English. Inside the panel, speakers follow the selected languages: an explicitly selected source wins, Auto-detect source uses the detected language, and translation uses the selected target. Panel source/target may still appear as extra auto-switch candidates, but they never override the detected outside-panel fallback voice.
- UX: changing the panel input language must not change how outside-panel text is read; changing the panel source/target changes only the panel speakers.

## Apple voice picker (Manh 2026-12-25)

- Spec: Settings → Audio → System voices lists only public Apple voices returned by `AVSpeechSynthesisVoice.speechVoices()`; Siri assistant voices are not exposed to third-party apps through that API. Novelty voices are filtered out, Premium/Enhanced quality is labelled, and voices sort best quality first.
- UX: the empty choice is **Best available**, not “System default”, because playback picks the highest-quality installed voice for the language. **Manage Voices…** opens macOS Accessibility → Spoken Content; **Refresh voices** reloads the list after downloading, and playback also looks up voices fresh so a new download works without restarting TransPeek.
