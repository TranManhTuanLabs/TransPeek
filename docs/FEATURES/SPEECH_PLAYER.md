# Speech Player (bản nháp)

> Trạng thái: **bản nháp** — mô tả player TTS (nút loa, auto-play, đọc nhanh RSVP).

## 1. Nút loa — play/pause/resume, hết mới stop; indicator loa TÁCH RIÊNG khỏi icon float (CHỐT 26/11/2026, thay luật cũ "bấm lần nữa là stop")

Luật cũ (trước 26/11): bấm loa lần nữa là stop luôn. Luật mới theo hành vi Speechify + NaturalReader (đã đọc source thật cả 2 extension — xem `docs/RESEARCH/tts-speechify-naturalreader/`): 1 nút loa = toggle Play/Pause, KHÔNG có nút Stop riêng. Áp dụng giống nhau cho mọi unit (1 từ, 1 câu, 1 đoạn — chỉ khác độ dài). Phạm vi: loa click-to-listen từ icon float (indicator loa). Nút loa panel (input/output) GIỮ NGUYÊN tạm thời (Manh 27/11 00:12) — không đổi glyph, không đổi hành vi (vẫn toggle = stop như cũ), vì user không nghe ở đó là chính. Loa trong Read mode (bật/tắt tiếng khi đọc RSVP) là control riêng, giữ nguyên.

- **Chưa phát → bấm loa = play** từ đầu unit.
- **Đang phát → bấm loa = pause**, giữ nguyên vị trí từ/câu đang dừng.
- **Đang pause → bấm loa = resume** đúng chỗ dừng (không phát lại từ đầu).
- **Hết unit → stop tự động**: reset vị trí về đầu, gỡ highlight, ẩn indicator loa.
- **Dừng giữa chừng = phím Esc** (CHỐT 30/11, thay luật cũ "không Esc" 26/11): Esc dừng phiên + ẩn indicator luôn, cả lúc đang phát lẫn lúc pause. Chỉ nhận khi app đang đọc đang ở trên cùng (xem mục Esc bên dưới). Không có nút Stop riêng.
- **Pause thì GIỮ NGUYÊN highlight** ở từ đang dừng (không gỡ như NaturalReader) — để user thấy đang dừng ở đâu, resume nhìn rõ.
- **Pause kết thúc khi indicator tự ẩn**: không có timeout riêng kiểu "sau 1 phút tự stop" — pause kéo dài được bao lâu tùy indicator còn hiện (hover vào indicator thì timer tạm dừng, resume lúc nào cũng được trong lúc đó); indicator tự ẩn sau 5s không tương tác thì phiên kết thúc lặng lẽ. (Sửa 26/11: luật cũ "pause vô thời hạn" bỏ — vì indicator phải có đường tự ẩn, nếu không sẽ kẹt.)
- **Play mới thay play cũ**: bấm loa unit khác trong lúc đang phát/pause thì dừng cái cũ (kèm indicator cũ), phát unit mới từ đầu (auto-detect ON: hover block khác + click; OFF: select text mới + click). Bấm lại đúng unit đang pause thì resume. Chỉ bấm loa mới mới hủy phiên cũ — select/hover text mới chỉ hiện icon float mới, phiên cũ vẫn chạy (không chồng tiếng vì chỉ có 1 phiên tại 1 thời điểm).
### Indicator loa — phần tử nổi RIÊNG, tách khỏi icon float (CHỐT 26/11 23:59)

Lý do tách: icon float chỉ có 1 cửa sổ — lúc đang phát, nó bị phiên loa chiếm (hover text khác không dịch được, mà select mới thì làm mất nút pause của tiếng cũ — tiếng cũ vẫn phát mà không còn nút nào). Cả Speechify (Pill Player) lẫn NaturalReader (minibar) đều tách player khỏi icon trigger. Tách rồi thì 2 phần tử độc lập, mỗi cái tự quản lifecycle của mình, không biết gì về nhau; điểm chung duy nhất là phiên TTS.

- **Indicator là phần tử nổi riêng** (tái dùng máy móc cửa sổ nổi của icon float), hiện ở đúng chỗ user bấm loa — vị trí tự nhiên, không bám theo text, không can thiệp vị trí thêm.
- **Biểu tượng theo trạng thái** (theo nguyên tắc "glyph cho biết lần bấm tới sẽ làm gì"): đang phát: ⏸ (`pause.fill`, bấm để pause); đang pause: ▶ (`play.fill`, bấm để resume). Nút loa panel (input/output) GIỮ NGUYÊN tạm thời — không đổi biểu tượng theo trạng thái (xem phạm vi ở đầu §1). Icon float KHÔNG hiện trạng thái phát nhạc nữa (xem `FLOAT_ICON_UX_SPEC.md`).
- **Hiện trong lúc ĐANG PHÁT** để user luôn bấm được để pause. Trong lúc **ĐANG PAUSE**, indicator chạy theo luật ẩn bình thường (auto-hide sau 5s, hover vào thì timer tạm dừng như luật auto-hide thường); khi indicator ẩn thì phiên kết thúc lặng lẽ (stop). Resume được trong lúc indicator còn hiện.
- **Alternative icon (icon giả trong Read) — click loa của nó = click loa icon float thật** (CHỐT 27/11 00:32): bắt đầu phiên nghe, indicator hiện ở đúng chỗ bấm (chỗ alternative icon đang đứng), ⏸/▶, luật play/pause/resume như thường. Alternative icon KHÔNG đổi sang hình loa khi đang nói nữa — giữ glyph A blue bình thường; trạng thái phát nhạc chỉ hiện trên indicator. Bấm lại alternative icon trong lúc đang phát = phát mới thay phiên cũ (pause/resume là việc của indicator). Hover vẫn dịch như cũ (Lite: chuyển tab center; Full: mở panel tại cursor). Nút loa của cửa sổ Read (bật/tắt tiếng RSVP) là control riêng, KHÔNG đổi, không thuộc luật này. Xem doc thiết kế `docs/UI/UX_DESIGN/FAST_READ_SELECT_ICON.md`.
- **Hiện tại (27/11): ĐÃ CÓ** — indicator loa riêng đã làm (tách khỏi icon float, hiện ⏸/▶, tự ẩn sau 5s lúc pause); icon float không còn ghim hay chặn hover lúc đang phát; nút loa panel GIỮ NGUYÊN (toggle = stop, 2 dạng loa như cũ); alternative icon trong Read cũng theo luật mới (click = bắt đầu phiên qua indicator, không đổi glyph khi đang nói). (Nút Play/Pause trong Read mode đã có sẵn `play.fill`/`pause.fill` — không thuộc phạm vi này.)

- Khi click indicator loa đang phát TTS, hover vào indicator loa hiện panel tab 2/3 chỉnh nhanh
  tốc độ 1x/1.2x/1.5x/2x, chọn giọng, autoswitch voice nhận diện 2 ngôn ngữ — khỏi
  vào Settings; hoặc làm control riêng như Speechify/NaturalReader (định hướng 16/11).

### Phím Esc dừng phiên nghe trên app khác (CHỐT 30/11/2026)

- **Esc = dừng speak + ẩn indicator luôn**, cả lúc đang phát lẫn lúc pause. Esc nghĩa chung là "cho biến đi", khớp luật sẵn "indicator ẩn = phiên kết thúc lặng lẽ". Pause đã có sẵn bằng cách bấm vào indicator, nên Esc không cần làm pause.
- **KHÔNG có phím Space để play/pause** khi đang speak ở app khác (CHỐT 30/11): Space thuộc về app đang đọc (cuộn/chèn chữ), tranh nhau gây loạn/trùng.
- **Chỉ nhận Esc khi đúng app đang đọc đang ở trên cùng**: app đang đọc được ghi lại lúc bấm loa (`start()`), Esc chỉ có tác dụng khi app đang ở trên cùng đúng là app đó VÀ khác TransPeek. Esc ở app khác (không phải app đang đọc) không làm gì. Esc trong cửa sổ Read vẫn đóng cửa sổ như cũ; Esc trong panel không làm gì.
- **Chi tiết kỹ thuật (Manh phát hiện 30/11): app đang đọc hiện CHƯA được ghi lại ở đâu** — không có chỗ nào lưu bundle id / pid của app đang speak. Nên lúc làm phải ghi lại app đó lúc bấm loa (khi `start()` chạy, lấy app đang ở trên cùng), rồi Esc chỉ nhận khi app đang ở trên cùng đúng là app đó và khác TransPeek. Trên Mac: `ContinuousSpeakController.speakingAppBundleID` (ghi lúc `start()`, xoá lúc `stop()`), `SpeakEscapeShortcut` nghe phím Esc toàn cục và chỉ gọi `stop()` khi điều kiện đúng; vì controller là @MainActor nên phải nhảy sang MainActor bằng Task trước khi đọc nó (sửa 30/11, commit `658457ea`). Trên Windows: làm theo cùng nguyên tắc — ghi lại app/cửa sổ đang đọc lúc bắt đầu speak, chỉ nhận Esc khi cửa sổ đó đang ở trên cùng và khác TransPeek.
- **Phạm vi**: chỉ áp cho click-to-listen trên app khác (icon float / alternative icon). Loa panel và loa Read không thuộc luật này.

### Read playback vs click-to-listen — 1 giọng tại 1 thời điểm (CHỐT 27/11 00:48)

Chỉ có 1 `ttsCoordinator` chung + 1 `AVSpeechSynthesizer` duy nhất nên không bao giờ chồng 2 luồng tiếng. Phiên mới thay phiên cũ, kể cả Read playback — cả 2 chiều:

- **Read đang phát → bấm loa nghe (icon float / alternative icon)**: Read DỪNG ở chỗ đang đọc (giữ nguyên vị trí slide/dòng), từ được nghe; bấm Play/Space thì Read đọc tiếp từ chỗ dừng. (Đã kiểm chứng code 27/11: `ContinuousSpeakController.start()` → `stop()` → `ttsCoordinator.stop()` → `synthesizer.stopSpeaking(at: .immediate)`; Read đi vào nhánh dừng, `isPlaying = false`.)
- **Click-to-listen đang phát → bấm Play / bật loa trong Read**: phiên click-to-listen BỊ DỪNG trước, rồi Read mới đọc. (Đã kiểm chứng code 27/11: `toggleTTS()` đã dừng trước qua `pause()`; nhưng `startTTSPlaybackTask()` gọi `speakContinuous` trực tiếp không `stop()` trước nên xếp hàng + nguy cơ bug delegate — Read tưởng đã đọc xong sớm, `SpeechPlayer` kẹt ở `.playing`, indicator có thể kẹt hiện. **SỬA: Read gọi `ttsCoordinator.stop()` trước khi bắt đầu `speakContinuous`.**)

## 2. Auto-play source / translation — accessibility spec (Manh 2026-12-12, not implemented on Mac yet)

Windows already has two independent toggles in Settings -> TTS Speech -> Preferences: **Auto-play source text** and **Auto-play translation result**. Mac should keep the same capability as an opt-in accessibility and hands-free feature. It mainly helps blind and low-vision users, language learners, and anyone who wants to hear the result without finding and pressing a speaker button. It is not a hearing-impairment feature by itself; captions/highlighting remain the visual support path.

### Settings and placement

- Two independent toggles, both **off by default** so speech never starts unexpectedly:
  - **Auto-play source text** — speak the input/source text after a translation result arrives.
  - **Auto-play translation result** — speak the translated output after a translation result arrives.
- Keep the two toggles together as one **Auto-play** group. First Mac placement: Settings -> Audio/TTS Preferences, near speech rate and voice choices.
- Later, if TransPeek gains enough accessibility controls, move the whole Auto-play group into an Accessibility section or tab. Do not create a new tab for only these two toggles, and do not split source/output into different places.
- Each toggle needs a short description under it, not only a label, so users understand that speech starts automatically when a result arrives.

### Trigger and order

- Trigger once when a new translation result is shown. Do not speak on every keystroke, hover, panel resize, provider-card expand/collapse, or unchanged result refresh.
- If both toggles are on: speak source first, then speak translation only after the source finishes.
- If only translation is on: speak translation directly.
- If only source is on: speak source only.
- Empty, whitespace-only, loading, and error results do not speak. If one side is empty, skip that side and continue with the other enabled side.
- A new result cancels any pending auto-play chain from the previous result before starting the new chain.

### Voice and language

- Inside the panel, source uses the explicitly chosen source language; only Auto-detect source uses the detected language. Outside the panel, hover/select Speak and Read always auto-detect the text itself, independent of the panel input language.
- Translation uses the target language.
- Mixed-language source or translation text uses the same auto-switch candidate set as Reader and on-page listening; do not add a separate language detector for auto-play.
- Use the existing per-language voice, accent, and speech-rate settings. Auto-play must not introduce a second voice configuration.

### Interruption and privacy rules

- One voice at a time. Auto-play replaces click-to-listen/Read speech, and starting Read or click-to-listen cancels auto-play and its pending translation step.
- Pressing a panel speaker manually cancels the pending auto-play chain. Pressing the speaker for the side currently auto-playing stops it; pressing the other speaker stops the current side and plays that side manually without chaining.
- Closing the panel stops auto-play and cancels the pending step, so speech does not continue unexpectedly after the user dismisses the result.
- Because auto-play can speak private text aloud, it stays opt-in, defaults off, and should not be enabled by onboarding or migration without explicit user action.

### Acceptance checks for implementation

- Four toggle combinations: off/off, source only, translation only, both on.
- Both on proves source finishes before translation starts, with no overlap.
- New result during source speech cancels the old pending translation.
- Manual speaker, panel close, Read start, and click-to-listen each cancel the pending chain.
- Empty/error result stays silent; unchanged result refresh does not repeat speech.
- Mixed-language text switches voices through the candidate set; outside-candidate text keeps the fallback/previous voice.

## 3. Đọc nhanh (RSVP) — đã chốt luồng vào 17/11, CHƯA LÀM

- (1) Option-click (Mac) / Alt-click (Windows) → RSVP thẳng.
- (2) Chuột phải icon → menu "Đọc nhanh".
- (3) Nút "Đọc nhanh" trong panel dịch.
- (4) Menubar/tray. (5) Shortcut global chỉ là fallback.
- + Settings toggle đổi click → RSVP cho người dùng RSVP là chính.
- Vị trí view đọc: **giữ cả 2 phương án** (tab dãn / panel riêng), quyết ở lúc prototype.
  Nếu làm tab phải **ẩn HOÀN TOÀN chức năng panel dịch** khi đang đọc.
- Engine RSVP (tham khảo SwiftRead): WPM mặc định 275, max 2000, chunk 1–6,
  ORP pivot = ký tự giữa `floor(n/2)`, chữ cam `#f6861f`.
- **Model A là hướng thực tế cho app native; Model B KHÔNG làm** (ngay cả Speechify
  cũng chỉ Model B ở site quen viết selector tay).

## Liên kết

- [Speech Engine](SPEECH_ENGINE.md)
- [TTS Word-Sync Highlight](TTS_WORD_SYNC_HIGHLIGHT.md)
- [Float Icon](FLOAT_ICON.md)
- [Panel UX (chưa viết)](../UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md)
