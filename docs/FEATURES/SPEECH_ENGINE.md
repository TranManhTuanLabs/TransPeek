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

### Engine lessons and invariants (2026-12-26)

These rules apply to VieNeu Nano and to every local or cloud speech engine
added later. They exist so a new engine stays a thin adapter instead of
becoming a second Speak/Read implementation.

1. **One shared engine-adapter and model framework.**
   - The shared framework owns the engine interface, voice catalogue shape,
     model manifest, download/install/remove/status, version and official
     link display, background model loading and synthesis, cancellation,
     error reporting, and fallback to the system voice.
   - A model manifest pins the exact revision, file list, sizes and hashes.
     Downloads write `.part` files first, verify before install or engine
     load, and can retry per file. Speak and preview never silently start
     a large model download; preview-before-download uses an official
     sample when available, then local synthesis after installation.
   - An engine adapter owns only what is engine-specific: phonemization,
     inference graphs or API calls, native bridge, voice identifiers, and
     converting engine output to the shared audio result. It does not own
     panel UI, Read/Speak controllers, pause/stop, highlight, or a private
     download/settings flow.
   - Executable engine code is bundled and signed with the app; runtime
     downloads are model/data only. This keeps the trust chain and store
     route clean, and updates to executable engines ride with app releases.
   - Catalogue visibility and Speak eligibility are separate: a voice may
     be listed and preview-only without ever being saved as the Speak/Read
     voice. Adding an engine means adding an adapter, catalogue and
     manifest to the shared framework — not parallel player logic.

2. **Speed has exactly one owner.**
   - For engines that return audio (local or cloud), synthesis produces
     natural-rate audio and the existing player/coordinator owns the user
     speed, WPM mapping, pause/resume position and highlight timing.
   - The adapter must not also time-stretch or rate-scale the audio unless
     the shared contract is explicitly changed and the player bypass is
     made visible in code and tests. Applying speed in both layers squares
     the rate (for example 2x becomes effectively 4x) and desynchronizes
     sentence highlight from what is heard.
   - System voices are the exception that proves the rule: there is no
     returned audio file, so the synthesizer utterance rate is the single
     owner for that path. Never stack utterance rate, adapter rate and
     player rate on the same utterance.
   - Regression check for every new engine: 0.5x, 1x and 2x change duration
     once, highlight stays with the spoken sentence, and pause/resume does
     not restart or skip audio.

3. **Stream and session lifetime is explicit.**
   - The coordinator/session retains the synthesis task, engine session,
     audio stream/player and prefetched next sentence until playback
     finishes, is cancelled, or fails. A local variable or a fire-and-forget
     task must never be the only owner of an in-flight stream; deallocation
     mid-stream is a silent-stop bug, not a cancellation feature.
   - Every utterance/session carries a generation or token. Stop, a new
     utterance, voice/model change, model removal and app quit invalidate
     the old generation; late synthesis chunks, callbacks and prefetches
     from an invalidated generation are dropped, so stopped speech never
     resumes by itself.
   - Pause keeps the session and position alive; stop tears it down.
     Buffers and temporary audio are released only after playback ends or
     cancellation completes. On synthesis error, fallback happens once for
     that utterance — never overlapping local audio, system voice and a
     late retry at the same time.
   - Regression check: stop during synthesis, stop during playback, rapid
     Speak → Speak, pause → resume, and remove-model-while-ready must all
     end with exactly zero or one voice speaking, never two.

4. **Auto Switch OFF still detects — it just keeps one voice.**
   - The Auto Switch voice toggle (default ON, free to turn off) controls
     per-word/per-segment voice switching only. OFF does not mean "no
     language detection" and must not silently fall back to a fixed English
     voice reading a Vietnamese passage.
   - With OFF, detect the dominant language of the passage or sentence
     once — or honour an explicit source/target language when the user has
     chosen one — then read the whole utterance with that single voice.
     Mixed-language words are pronounced by that one voice; that is the
     user's escape hatch when autoswitch misrecognises too often.
   - With ON, the existing sequence-scored autoswitch may switch voices at
     segment boundaries. The toggle therefore changes switching behaviour,
     not whether the app understands which language it is reading.
   - Regression check: OFF with a Vietnamese passage picks the Vietnamese
     voice for the whole passage, OFF with an English passage picks the
     English voice, and neither switches mid-sentence; ON still switches
     on the mixed-language sample.

5. **Tokenization belongs to each adapter and follows that model's vocab.**
   - Never copy one model's character loop into another adapter blindly.
     VieNeu Nano's vocab stores single Unicode code points, including
     combining marks as separate tokens (`t` and U+032A for `t̪`), so its
     adapter iterates Unicode scalars like the official Python pipeline.
     Iterating Swift `Character` graphemes dropped the whole `t̪`, which
     made “mắt” sound like “má” on Tests #551.
   - A future model whose vocab contains multi-scalar tokens (for example
     a combined phoneme or digraph) must use longest-match tokenization;
     BPE/SentencePiece models must use their own tokenizer. The shared
     engine frame owns playback and session behaviour, never a universal
     phoneme tokenizer.
   - Regression check for every new adapter: minimal pairs that differ
     only by a final consonant or combining mark must keep distinct token
     ids before synthesis.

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

## Auto Switch voice toggle (Manh 2026-12-24)

- Spec: Settings → Audio → System voices, below the Vietnamese voice picker and above Test, shows **Auto Switch voice**, default ON and free. ON keeps candidate-set voice switching in Read and Speak. OFF reads the whole unit with one voice for the selected language, with no mid-sentence switching, so misrecognition cannot make the English voice read Vietnamese words or vice versa.
- UX: fixed description under the toggle: “Turn off to read with one voice for the selected language, without switching voices mid-sentence.”

## Voice language rule (Manh 2026-12-26)

- Spec: text picked outside the panel (hover/select Speak and Read) always auto-detects its own language to choose the voice, independent of the panel input language; undetectable text falls back to English. Inside the panel, speakers follow the selected languages: an explicitly selected source wins, Auto-detect source uses the detected language, and translation uses the selected target. Panel source/target may still appear as extra auto-switch candidates, but they never override the detected outside-panel fallback voice.
- UX: changing the panel input language must not change how outside-panel text is read; changing the panel source/target changes only the panel speakers.

## Apple voice picker (Manh 2026-12-25)

- Spec: Settings → Audio → System voices lists only public Apple voices returned by `AVSpeechSynthesisVoice.speechVoices()`; Siri assistant voices are not exposed to third-party apps through that API. Novelty voices are filtered out, Premium/Enhanced quality is labelled, and voices sort best quality first.
- UX: the empty choice is **Best available**, not “System default”, because playback picks the highest-quality installed voice for the language. **Manage Voices…** opens macOS Accessibility → Spoken Content; **Refresh voices** reloads the list after downloading, and playback also looks up voices fresh so a new download works without restarting TransPeek.
