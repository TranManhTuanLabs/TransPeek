# TTS Word-Sync Highlight — highlight từ/câu theo giọng đọc (bản nháp)

> Trạng thái: **bản nháp** — spec, CHƯA LÀM. Mac làm trước, Windows theo sau (Manh 27/11 01:35, ghi spec cho highlight word/sentence sync, 2 repo).
>
> Ý tưởng: khi giọng đọc tới đâu thì chữ sáng tới đó — từ đang đọc highlight một màu, câu đang đọc highlight một màu khác — để mắt theo kịp tai. Học theo NaturalReader (bọc câu trong span + 2 lớp highlight câu/từ, auto-scroll) và Speechify, làm bằng API native.

## 1. Phạm vi — 1 component chung cho Reader RSVP (Full + Lite + Nghỉ)

**Tên gọi (Manh 2026-11-27): "Reader RSVP" (trình đọc RSVP).** Cửa sổ Full + panel Lite + cửa sổ Nghỉ đều là các mặt của cùng 1 trình đọc RSVP — cùng 1 engine (`RSVPEngine`) + cùng 1 ViewModel (`RSVPViewModel`), chỉ khác chỗ hiển thị. Tên "Fast Read" trên giao diện (menu, Settings) giữ nguyên — đó là tên tính năng người dùng thấy; "Reader RSVP" là tên khái niệm trong docs/code. Trình đọc file local (PDF/doc/TXT/MD, bước 3) sau này cũng là 1 mặt của cùng Reader RSVP này, không phải trình đọc khác.

- **Làm:** highlight từ đang đọc + câu đang đọc theo giọng, trong 3 bề mặt đọc RSVP — **Full window** (Style 1 RSVP Focus + Style 2 Basic Reading), **Lite panel** (CompactReadingView) và **cửa sổ Nghỉ** — bằng **1 component chung**, không làm 2–3 bản. Component này giữ trạng thái "từ hiện tại + câu hiện tại" và các bề mặt chỉ render lại từ cùng một trạng thái đó.
- **Overlay trên trang đã có sẵn — tham chiếu, KHÔNG làm lại:** khi nghe trên trang (chaining, đọc nối tiếp), `ReadingIndicatorOverlay` (`Sources/UI/ReadingIndicator/ReadingIndicatorOverlay.swift`) đã highlight câu (tím nhạt Speechify) + từ (chàm Speechify) theo giọng, qua `ContinuousSpeakController` + `onWordRange`. Spec này chỉ định nghĩa highlight cho **bề mặt Read**; overlay trên trang giữ nguyên, không sửa, không làm bản thứ hai.
- **Kiến trúc highlight (Manh 2026-11-27): 1 mô hình chung + 2 cách vẽ riêng.** Highlight trong Reader RSVP và highlight overlay trên trang (bước 2, đọc nối tiếp) **dùng chung mô hình** — cùng 1 trạng thái (từ/câu/cụm/block nào đang đọc), cùng bảng màu + các lớp (đã chốt theo Speechify — xem §2), cùng luật (pause thì giữ highlight, hết unit thì gỡ). Nhưng **cách vẽ tách riêng**, vì 2 chỗ vẽ khác nhau về bản chất:
  - Reader RSVP: chữ là của mình, tự vẽ chữ nên tô highlight trực tiếp lên chữ được — chính xác, không cần AX, không cần cửa sổ overlay.
  - Overlay trên trang: chữ là của app khác (Safari/Chrome/Preview...), không sửa được chữ của họ nên phải vẽ 1 cửa sổ overlay trong suốt đè lên trên, vị trí lấy qua AX (rect — xem khái niệm ở §3). Rect có thể lệch/thiếu tùy app, phải ẩn khi cuộn và lấy lại rect.
  Hệ quả: **trải nghiệm giống nhau** (cùng màu, cùng luật pause/hết — người dùng chỉ thấy highlight đi theo giọng, không phân biệt là trong Reader hay trên app khác); **trình bày nhìn giống nhau** (cùng màu, cùng lớp) nhưng **độ chính xác khác nhau** (trong Reader luôn chính xác vì chữ của mình; trên app khác phụ thuộc AX). Khi làm highlight cho trình đọc file local (bước 3) thì nối vào mô hình chung này, không viết hệ highlight mới.
- **Ngoài phạm vi:** PDF/file reader (Step 3, làm sau, riêng — nhưng khi làm thì là 1 mặt của Reader RSVP, dùng chung mô hình highlight ở trên, không phải trình đọc khác); highlight trên panel dịch (panel dịch là chỗ xem bản dịch, không phải chỗ nghe-đọc theo giọng); highlight trên icon float (icon không hiện trạng thái phát nhạc — xem `SPEECH_PLAYER.md` §1).

## 2. Hành vi — luật highlight (CHỐT theo luật loa)

- **Từ hiện tại highlight chàm Speechify, câu hiện tại highlight tím nhạt Speechify** — đúng 2 màu đã dùng ở overlay trên trang, để mắt user không phải học lại 2 bộ màu. Màu lấy từ Settings **"Highlight colors"** (6 lớp) — **không hardcode màu mới trong spec này**. Màu mặc định hiện tại: từ `#5666F0`, câu `#ABB3FE` (đoạn `#BFF2B3`, cụm `#FFC2D1`, vạch dọc `#8CBFFF`, gạch chân `#5666F0` — 4 lớp này chỉ dùng ở overlay trên trang, không dùng trong Read).
- **Pause thì GIỮ NGUYÊN highlight ở từ đang dừng** (không gỡ như NaturalReader) — cùng luật với `SPEECH_PLAYER.md` §1: để user thấy đang dừng ở đâu, resume nhìn rõ. Highlight chỉ gỡ khi phiên kết thúc.
- **Hết unit thì gỡ highlight** — đọc hết đoạn/bài thì reset vị trí về đầu, gỡ highlight (cùng luật "hết unit → stop tự động" ở `SPEECH_PLAYER.md` §1).
- **Highlight đi theo giọng (follow):** khi giọng sang từ ở slide/dòng khác thì focus + highlight chuyển theo tới slide/dòng chứa từ đó (auto-scroll/follow, không để highlight chạy ra ngoài màn hình). Style 1: chuyển slide chứa từ; Style 2: chuyển dòng chứa từ.
- **Resume thì highlight tiếp tục từ chỗ dừng** — không phát lại từ đầu, không highlight lại từ đầu; vị trí từ/câu được giữ như vị trí phát lại của `speakContinuous` (xem §3).
- **Tắt loa (speaker OFF) thì không highlight** — Read chạy bằng đồng hồ WPM im lặng thì chỉ có focus RSVP (chữ cam ORP pivot) như hiện tại, không thêm highlight từ/câu.

## 3. Cơ chế (mac) — dùng sẵn `speakContinuous` + `onWordRange`

Hiện trạng code (đã đọc, khớp thực tế):

- `RSVPViewModel.startTTSPlaybackTask()` (Style 1) và `startStyle2TTSPlaybackTask()` (Style 2) trong `Sources/FastRead/RSVPView.swift` đã gọi `ttsCoordinator.speakContinuous(utteranceText, language:)` với callback `onWordRange`. Callback này **đã map được word range → từ toàn cục → slide/dòng chứa từ** (qua `utteranceRanges` + `engine.slides` / `style2LineStartWordIndices) và đã dịch focus theo từ (`currentSlideIndex` / `style2CurrentLineIndex`). **Chưa có highlight trực quan từ đang đọc trong slide/dòng** — callback hiện chỉ đổi focus, chưa vẽ highlight.
- Trong slide/dòng, view hiện chỉ render từ đang đọc dạng RSVP (chữ lớn + ký tự ORP pivot màu cam `#f6861f`) — đó là **focus RSVP, không phải highlight word-sync**. Highlight word-sync là lớp phủ thêm (nền màu) trên từ/câu trong phần text đang đọc, khác với chữ cam ORP.

Cách làm (mac):

- **Dùng sẵn callback `onWordRange`**, không thêm API TTS mới: macOS cho word-range miễn phí qua `AVSpeechSynthesizer willSpeakRangeOfSpeechString` (xem `recommendation.md` §3). Mỗi lần callback bắn, component chung cập nhật (a) từ hiện tại (range của từ trong text gốc) và (b) câu hiện tại (câu chứa từ đó, tách theo cùng cách tách câu của overlay — xem `ContinuousSpeakController.sentenceRanges`).
- **1 trạng thái chung, các bề mặt render:** trạng thái "từ hiện tại + câu hiện tại" sống trong `RSVPViewModel` (chủ của cả Full + Lite + Rest window), các view chỉ đọc trạng thái đó để vẽ highlight. Không làm 2–3 bộ trạng thái riêng (tránh lệch nhau khi chuyển bề mặt).
- **Khi provider không có word-range thì chỉ highlight theo câu/slide:** `speakContinuous` đã có fallback này — nếu provider không hỗ trợ word tracking thì không có range nào được báo, caller chỉ dịch chuyển khi utterance kết thúc (xem comment trong `TTSCoordinator.speakContinuous`). Khi đó highlight từ tắt (không có từ để highlight), chỉ highlight câu/slide hiện tại theo nhịp utterance. **Không bịa range, không ước lượng thời gian từ** — không có range thì không highlight từ.
- **Highlight là lớp nền (background), không sửa text:** vẽ nền màu sau chữ (như overlay trên trang vẽ fill sau text), không chèn tag/sửa DOM (không có DOM để sửa — native khác extension ở điểm này), không đổi màu chữ (trừ ký tự ORP pivot cam đã có sẵn).

### Khái niệm cần biết

- **Rect (khung hình chữ nhật):** vị trí chính xác của 1 từ/câu/cụm trên màn hình — gồm tọa độ x, y (góc trái-trên) + chiều rộng + chiều cao. Muốn tô highlight lên 1 từ thì phải biết chính xác rect của từ đó; không biết rect thì không tô đúng chỗ được, dù biết giọng đang đọc tới từ nào.
- **AX (Accessibility):** bộ công cụ của macOS cho phép app mình hỏi app khác "đoạn text này nằm ở khung nào trên màn hình?" — qua `AXBoundsForRange` (xem `HoverBlockText.bounds(for:in:)`). Bên Windows, công cụ tương đương là UIA (`TextPattern.GetBoundingRectangles()`). AX là cách duy nhất trên macOS để lấy khung của từ/câu/cụm trong app khác (Safari, Chrome, Preview, Word...).
- **Speech marks / timepoints:** mốc thời gian từng từ do dịch vụ TTS cloud trả về — cho biết từ nào bắt đầu/kết thúc lúc nào trong audio. Đây là cách biết giọng đang đọc tới từ nào khi dùng giọng cloud (không có word-range trực tiếp như giọng hệ thống). Azure AI Speech gọi là "timepoints"; NaturalReader gọi là "speech marks" (audio + marks, poll mỗi 50 ms).
- **Vì sao phải thử trên từng app:** không phải app nào cũng trả rect từ đúng. Có app trả khung từ khá chuẩn; có app chỉ trả một phần — có lúc trả khung của cả đoạn thay vì từng từ, hoặc không trả gì. Nên khi làm overlay trên trang (bước 2) phải thử thực tế trên từng app (Word/Edge/Chrome...): app nào cho rect từ chính xác thì mới vẽ highlight từ trên app đó được; app nào không cho thì rơi về chỉ tô cả đoạn.
- **Mac khác Windows ở điểm này:** macOS cho word-range **miễn phí** qua delegate `AVSpeechSynthesizer willSpeakRangeOfSpeechString` — giọng hệ thống đang đọc tới từ nào thì biết ngay, không cần spike (xem cách làm ở trên). Windows không có tương đương (WinRT `SpeechSynthesizer` không có word-boundary callback) nên bên Windows muốn highlight theo từ thì cần spike cloud TTS trả speech marks (xem §6). Nói cách khác: trong Reader RSVP, mac lấy từ đang đọc từ delegate hệ thống; còn rect từ trên app khác (overlay) thì cả 2 nền tảng đều phải lấy qua AX/UIA và đều phải thử từng app.

## 4. Dấu phẩy — hướng sửa theo `rsvp-report.md` §6.5 (bước sau, chưa chốt số)

- **Hiện tại:** code dùng **1 utterance liên tục** (`speakContinuous` → 1 `AVSpeechUtterance` cho toàn bộ text còn lại, giữ nguyên dấu phẩy, không set `preUtteranceDelay`/`postUtteranceDelay`). Khoảng lặng ở dấu phẩy hoàn toàn do giọng Apple tự ngắt; trong khoảng lặng đó không có callback `onWordRange` nào nên highlight đứng yên ở từ trước dấu phẩy — đó là hành vi đúng (highlight chờ giọng), không phải lỗi highlight.
- **Hướng sửa (theo §6.5 — hướng chính, học từ Apple docs): tách utterance theo cụm-câu, chỉnh pause bằng `postUtteranceDelay`.** Cụm kết thúc ở cuối câu/mệnh đề/cuối đoạn (giống `BuildPhrases` bên Windows), mỗi utterance có `postUtteranceDelay` tự chỉnh (vd phẩy ~0.1–0.2 s thay vì pause mặc định của giọng). **Ràng buộc:** cụm phải đủ dài (cap ~20 từ) và **KHÔNG tách ở mọi dấu phẩy** — đoạn phẩy dày (mỗi 4–6 từ lại có phẩy) mà tách ở mọi phẩy thì mỗi utterance chỉ 4–6 từ, càng rời rạc hơn; phẩy chỉ là pause NHẸ bên trong cụm, điểm tách là cuối câu/mệnh đề/cuối đoạn.
- **Đánh đổi khi tách utterance:** phải nối lại word-tracking qua nhiều utterance (range phải cộng dồn offset từng utterance — cùng cách `SpeechPlayer` đã cộng offset khi resume), và có nguy cơ nghe "đứt quãng" nếu delay đặt sai.
- **CHƯA CHỐT — cần test nghe thật trước khi chốt số:** test A/B cùng đoạn text ở 1x vs 2x vs 4x, 2 giọng (en-US/en-GB, nam/nữ), ghi lại pause ở phẩy có dài bất thường không; chỉ chốt số delay sau khi nghe thật. **Hướng tách utterance này là bước sau** — spec word-sync này không bắt buộc làm cùng lúc; làm highlight trước trên 1 utterance liên tục, tách utterance làm sau khi đã test nghe.
- **Không làm:** tiền xử lý text (thay/bớt dấu phẩy) — làm méo text gốc, phải giữ song song 2 bản text (bản hiển thị + bản đọc, dễ lệch range highlight); chỉ cân nhắc nếu hướng tách utterance quá phức tạp.

## 5. Pro gate — word-sync hiện đang FREE, đổi sang Pro cần Manh chốt riêng

- `ProGate.wordSyncEnabled` (`Sources/FastRead/RSVPView.swift` dòng ~5–21) hiện = `true` — **word-sync đang FREE** (Manh 2026-11-21). Đây là điểm cắt duy nhất: đặt thành `false` thì read-along rớt về đồng hồ WPM im lặng ngay cả khi bật loa.
- **Spec này KHÔNG đổi gate.** Word-sync có trong kế hoạch Pro nội bộ (AI TTS + word-sync là mục Pro), nhưng đổi từ FREE sang Pro là quyết định sản phẩm — **cần Manh chốt riêng**, không tự đổi trong spec này và không tự đổi khi triển khai spec này. (Ghi chú trong code: nếu gated thì có thể phát DEMO ngắn bằng giọng khác — ý tưởng demo, CHƯA làm.)

## 6. Chưa chốt / cần spike

- **Số `postUtteranceDelay` cho từng loại dấu câu** (phẩy / chấm / cuối đoạn) — chưa có số, cần test nghe thật (§4) rồi mới chốt.
- **Hành vi khi provider không có word-range** — spec chốt fallback "chỉ highlight câu/slide" (§3), nhưng chưa test thực tế với provider cloud (nếu sau này thêm giọng cloud): highlight câu có nhảy đúng nhịp không, có cần ước lượng thời gian câu không.
- **SSML `<break>` trong 1 utterance** (`AVSpeechUtterance(init?(SSMLRepresentation:))`) — chưa kiểm chứng giọng macOS có tôn trọng `<break time="..."/>` không; nếu có thì chỉnh pause ở phẩy ngay trong 1 utterance mà không cần tách. Cần test nhỏ trước khi dựa vào hướng này.
- **Windows (làm sau mac) — CHƯA spike:** WinRT `SpeechSynthesizer` **KHÔNG có** word-boundary callback → highlight theo câu (không theo từ) là mức làm được ngay; muốn highlight theo từ thì cần cloud TTS trả speech marks (kiểu NaturalReader: MP3 + speech marks) — **cần spike kiểm chứng trước khi chốt** UI highlight-từ trên Windows. Không chốt UI Windows trong spec này.

## 7. Hướng SwiftRead — đánh giá + quy tắc chi phí cloud (Manh 2026-11-29)

Đánh giá 4 mục trong báo cáo SwiftRead (`docs/RESEARCH/tts-speechify-naturalreader/swiftread-apk-read-tts-report.md` §11.10) đối chiếu code hiện tại — kết luận: **nối tiếp được, không đập đi xây lại**, trừ mục (2) trên trang là không áp dụng. Đánh giá riêng 2 ngữ cảnh: trên trang (ngoài reader, giọng là đồng hồ) và trong reader (Full/Lite, có timer WPM RSVP).

**Lưu ý (Manh 2026-11-29 16:16): "trên trang không có timer WPM" KHÔNG có nghĩa là trên trang không chỉnh được tốc độ đọc.** Trên trang không có timer WPM kiểu RSVP (đồng hồ đếm từ để nhảy slide), nhưng **tốc độ giọng vẫn chỉnh được** — qua panel nhanh trên indicator (1x/1.2x/1.5x/2x, xem `SPEECH_PLAYER.md` §1) và Settings → TTS. Vì giọng là đồng hồ nên đổi tốc độ giọng thì cả giọng lẫn highlight đều chạy nhanh/chậm theo. Điểm khác thật giữa 2 nơi là **đồng hồ dẫn dắt** (giọng vs timer WPM), không phải có/không có chỉnh tốc độ — nên 2 ngữ cảnh vẫn đánh giá riêng, không gộp làm 1.

**CHỐT theo hướng SwiftRead (Manh 2026-11-29 14:33):** triển khai hết được — mục (1), (4), (5) chung cho cả trên trang lẫn trong reader; mục (2) chỉ trong reader khi có cloud — trên trang không áp dụng với TTS on-device hiện tại (xem dưới); mục (6) tạm khoá (xem dưới).

- **(1) WordPlayer 1 interface + 2 driver — TIẾP TỤC cả 2 nơi.** Trên trang: bọc driver TTS hiện có bằng interface + con trỏ token, không cần driver visual riêng — driver visual chỉ để đọc im lặng bằng timer WPM trong reader; trên trang giọng là đồng hồ duy nhất, chỉnh tốc độ nằm trong chính driver TTS. Trong reader: thống nhất 2 clock đã có (TTS + timer WPM) dưới 1 interface + 1 con trỏ chung. Lỗi "Full đọc ngắt từng từ" đã hết trên main (1 utterance liền mạch từ 21/11) nên mục này chỉ còn là thống nhất interface, không phải sửa audio.
- **(2) Part + timepoints — trên trang KHÔNG ÁP DỤNG với TTS on-device hiện tại; trong reader TIẾP TỤC** (on-device không cần; thêm cloud thì viết thêm đường audio part bên cạnh đường utterance hiện có). Trên trang app vẫn lấy được block/câu/cụm/đoạn qua AX — chia part theo text thì làm được (đó là mục (4)) — nhưng prefetch + timepoints thì không có ý nghĩa với TTS on-device: tổng hợp tức thì, miễn phí, vị trí từ đã có live qua `willSpeakRange`; prefetch thì cần cầm cả tài liệu trước, còn text trên trang chỉ khám phá dần từng block khi đọc. Timepoints chỉ có ý nghĩa khi nào on-page dùng cloud (chưa có trong kế hoạch — Pro cloud chỉ trong reader); lúc đó làm được dạng giới hạn (block hiện tại + block tiếp theo làm part), quyết riêng sau.
- **(4) Tokenize trước, map chỉ số token — TIẾP TỤC cả 2 nơi.** Trên trang: mở rộng splitter câu/cụm có sẵn thành tokenizer từ + map. Trong reader: đã có 80% (word index đã chính là token index), chỉ cần gom thành 1 `TokenIndexMap` thống nhất.
- **(5) Cloud hay on-device — TIẾP TỤC cả 2 nơi.** Abstraction provider đã có; Apple `willSpeakRange` đang chạy. Cloud chỉ là 1 provider mới.
- **Làm 1 lần trên main rồi copy nguyên sang nhánh**, chỉ đổi đúng default toggle Show + màu mặc định + default `LineFollows` trong `Constants.swift` + `HighlightColors.swift` (không phải tham số AppDelegate — cả 2 bên đều gọi `ReadingIndicatorOverlay()` không tham số).
- **Triển khai sau reset tuần (Manh 2026-11-29):** đợi reset limit tuần (thứ Hai 2026-11-30 02:58) rồi tạo nhánh `feature/wordplayer-tokenize` và làm theo thứ tự: (1) tokenize + map chỉ số token (nền móng) → (2) WordPlayer (1 protocol + 1 con trỏ `currentTokenIdx` chung) → (3) highlight chạy theo từng từ trong reader + resume đọc tiếp từ đúng từ đã dừng (thay vì đầu slide).
- **(6) Bấm vào từ thì nhảy tới từ đó — TẠM KHOÁ (Manh 2026-11-29 16:11):** click vào từ KHÔNG được tua/nhảy và KHÔNG được đổi thanh seek — click vào từ vẫn để tra từ (dịch/từ điển) như hiện tại. Khoá tạm, mở lại khi nào chốt riêng. (Trước đó đã chốt không làm trong reader.)

### Auto-switch language — tự chuyển giọng theo ngôn ngữ trong context (Manh 2026-11-29 20:22, thêm vào plan)

- **Vấn đề:** context (1 đoạn văn) chứa 2 ngôn ngữ thì giọng phải tự chuyển theo từng đoạn — vd Manh cần English + Vietnamese. Nhưng cặp EN–VI mà ghi cứng vào code thì user nước khác không dùng được (vi phạm quy tắc không hardcode 2026-11-16).
- **Ưu tiên dùng source/target đã set (Manh 2026-11-29 20:24) — lớp 1, không cần nhận diện:** khi speak thì giọng theo đúng text đang đọc — speak text gốc thì dùng giọng của source language, speak bản dịch thì dùng giọng của target language. User đã set sẵn source/target trong panel nên không cần nhận diện, không sợ nhận diện sai. Nhận diện (lớp 2 dưới đây) chỉ dùng khi ngôn ngữ chưa biết, hoặc khi 1 text chứa 2 ngôn ngữ bên trong.
- **Cách chung (không hardcode) — lớp 2, nhận diện theo đoạn:** user chọn tập ngôn ngữ mình nghe trong Settings (mặc định: **English + ngôn ngữ hệ thống** — vd máy Manh: EN + VI; máy user Pháp: EN + FR; đổi được trong Settings). Đoạn nào ngôn ngữ chưa biết (vd 1 text chứa 2 ngôn ngữ bên trong) thì nhận diện ngôn ngữ của đoạn đó, rồi TTS driver chuyển giọng theo.
- **Mặc định 1 ngôn ngữ là English (Manh 2026-11-29 20:22):** English là ngôn ngữ gốc của app + ngôn ngữ phổ biến nhất, nên làm fallback mặc định (đoạn nào nhận diện không chắc thì đọc bằng giọng English). Mặc định chứ không ghi cứng — user đổi được trong Settings.
- **Nhận diện (mac, đã tra Apple docs + kiểm chứng code):** `NLLanguageRecognizer` (framework NaturalLanguage, macOS 10.14+) — `processString(_:)` + `dominantLanguage` / `languageHypotheses(withMaximum:)`; gợi ý bằng `languageHints` để đoạn ngắn vẫn nhận diện đúng. **KHÔNG đặt `languageConstraints`** — đã sửa lại 2026-12-01 sau khi đọc `Sources/Services/LanguageDetector.swift`: code này ghi rõ bài học đắt (CI #249–#251) — nhét ~100–250 ngôn ngữ vào constraints làm recognizer vỡ hẳn (tiếng Ba Lan rõ ràng mà nhận thành English rồi Indonesian), thu hẹp còn mã 2 ký tự hay hạ gợi ý English cũng không cứu được; recognizer chính xác nhất khi KHÔNG đặt constraints (dùng đủ model có sẵn, ~60 ngôn ngữ lớn) + `languageHints`. Tập ngôn ngữ user chọn ({EN, VI}…) chỉ quyết định giọng nào có sẵn để dùng, KHÔNG giới hạn recognizer. Lưu ý theo Apple docs: đoạn càng dài càng chính xác, từ đơn thì độ chính xác thấp hơn — nên từ nào nhận diện không chắc thì giữ giọng từ trước (kế thừa), còn từ nào nhận diện chắc là tiếng Anh thì chuyển giọng Anh dù nó đứng giữa câu Việt (xem mục "Nhận diện theo TỪ" ở dưới — sửa lại 2026-12-01, trước đây doc này ghi "từ mượn thì KHÔNG chuyển giọng", đã sai).
- **Chuyển giọng = chia utterance theo chuỗi từ cùng ngôn ngữ (run):** mac `AVSpeechSynthesizer` 1 utterance chỉ mang 1 giọng — nên TTS driver xếp 1 utterance cho mỗi chuỗi từ liên tiếp cùng ngôn ngữ, mỗi utterance dùng giọng của ngôn ngữ chuỗi đó. Nhờ `TokenIndexMap` (bước 1) đã biết ranh giới chuỗi + ngôn ngữ từng chuỗi nên driver chỉ việc đổi giọng ở ranh giới.
- **Phạm vi:** nằm trong TTS driver chung nên chạy ở cả 2 nơi — trên trang (click-to-listen + đọc nối tiếp) và trong reader (Full/Lite). Đây chính là engine cho control "autoswitch voice nhận diện 2 ngôn ngữ" đã nêu trong `SPEECH_PLAYER.md` §1 (panel nhanh trên indicator).
- **Windows:** chưa có cơ chế nhận diện tương đương đã kiểm chứng — chat Windows kiểm chứng cơ chế detection của mình (không đoán tên API), nguyên tắc chung giữ nguyên (tập ngôn ngữ user chọn + fallback English + không chuyển giọng với đoạn quá ngắn).
- **Thứ tự làm:** WordPlayer đã xong và gộp vào main (PR #12, 2026-12-01). Lớp 2 đang làm trên nhánh `feature/auto-switch-highlight` (xem mục dưới) — cần `TokenIndexMap` + TTS driver đã thống nhất rồi mới gắn auto-switch lên trên.
- **Nguyên tắc chung (Manh 2026-11-29 21:03): TTS speak theo ngôn ngữ trong context, switch giọng cho đúng.** Giọng đi theo text đang đọc, không đi theo 1 ngôn ngữ cố định:
  - Context trộn EN + VI trong câu → nhận diện từng đoạn + auto-switch.
  - Context chỉ EN → speak đúng giọng EN (không cần switch).
  - Context chỉ VI → speak đúng giọng VI (không cần switch).
- **Trường hợp cụ thể (context EN+VI, target VI):**

  | # | Source | System | Tập TTS mặc định | Đọc text gốc (trộn EN+VI) | Đọc bản dịch |
  |---|---|---|---|---|---|
  | 1 | Auto (thường dùng nhất) | EN | {EN, VI} | Nhận diện từng đoạn (không giới hạn constraints), giọng theo đoạn | Giọng VI theo target |
  | 2 | English (chọn thẳng) | EN | {EN, VI} | Bắt đầu giọng EN + gợi ý EN; đoạn nào chắc là VI thì chuyển VI, hết đoạn VI thì về EN | Giọng VI |
  | 3 | Auto | VI | {EN, VI} | Như case 1 | Giọng VI |
  | 4 | English | VI | {EN, VI} | Như case 2 | Giọng VI |

  Tập TTS = {English (fallback)} ∪ {ngôn ngữ hệ thống} ∪ {source nếu chọn thẳng} ∪ {target}, bỏ trùng — không ghi cứng cặp nào. System EN hay VI đều ra {EN, VI} trong ví dụ này vì VI đã có trong target. Nhận diện chỉ chạy khi cần (source Auto hoặc text trộn 2 ngôn ngữ); đoạn quá ngắn hoặc nhận diện không chắc thì không chuyển giọng, giữ giọng hiện tại.

### Lớp 2 — hướng làm đã chốt + kết quả tra cứu (Manh 2026-12-01, đang làm trên nhánh `feature/auto-switch-highlight`)

**Lớp 1 đã chạy sẵn, không cần làm (kiểm chứng code 2026-12-01):** loa input trong panel gọi `speak(..., language: sourceLanguage)`, loa output gọi `speak(..., language: targetLanguage)` — giọng đã theo đúng text đang đọc. Chỉ còn lớp 2 (text trộn 2 ngôn ngữ trong 1 đoạn).

**Tra cứu đổi giọng có bị giật/khựng không (2026-12-01, báo cáo đầy đủ ở `docs/RESEARCH/avspeechsynthesizer-voice-switch/report.md`):**
- **Kết luận: mượt nếu làm đúng cách, nhưng Apple không cam kết mượt tuyệt đối — phải nghe thử thật sau khi làm xong.** Apple chỉ nói khoảng lặng giữa 2 utterance tối thiểu bằng tổng 2 độ trễ (đặt 0 thì tối thiểu là 0), không hứa là không có khoảng lặng; không có số đo chính xác nào được công bố, con số mili-giây nào cũng là bịa.
- **Cắt ở ranh giới câu thì nghe như ngắt câu tự nhiên; cắt giữa chừng 1 câu thì sẽ nghe rõ (khựng/ngắt ngữ điệu).** Tra cứu ban đầu kết luận nên chia theo câu để tránh khựng — nhưng Manh SỬA LẠI 2026-12-01: **cái khựng đó chấp nhận được, vì cái dở hơn là giọng Việt đọc từ Anh sai phát âm, nghe khó chịu.** Từ Anh chèn trong câu Việt PHẢI đọc bằng giọng Anh — giọng Việt thuần không đọc hay được từ Anh. Nên chia đoạn theo TỪ (chuỗi từ cùng ngôn ngữ), không theo câu (xem mục "Nhận diện theo TỪ" ở dưới).
- **Đổi giọng: không thấy ai báo có tiếng "tách", khởi động lại hay giật** — chỉ nghe như đổi người đọc (giọng Anh rồi giọng Việt). Lần đầu dùng 1 giọng thì chậm (~300 ms đến 1 giây), dùng lại thì nhanh — nên giữ sẵn 1 synthesizer duy nhất + cache giọng đã dùng (provider đã cache `cachedVoices`).
- **Cách làm đúng:** 1 synthesizer duy nhất giữ lâu dài, mỗi đoạn ngôn ngữ là 1 utterance mới, **xếp tất cả vào hàng đợi ngay từ đầu** — KHÔNG nối từng cái qua `didFinish` (cách nối đó chậm hơn vì phải đợi câu trước dứt hẳn mới gọi câu sau), độ trễ pre/post đặt 0.
- **Highlight từng từ vẫn chạy được:** Apple báo vị trí từ theo từng utterance riêng, tính từ đầu đoạn đó — app cộng thêm vị trí bắt đầu của đoạn là ra đúng từ trong cả bài.
- **Lưu ý test:** chưa thấy lỗi riêng trên macOS mới về nối câu/đổi giọng; chỉ có 1 báo cáo giọng Enhanced bị im khi bật App Sandbox — lúc test nhớ thử giọng Việt trên bản sandbox.

**Các bước làm (mỗi bước 1 commit riêng — đẩy liền nhau, CI hủy run
cũ chỉ chạy run cuối, xem commit nào đỏ thì biết đúng bước đó hỏng
để revert/sửa riêng — Manh 2026-12-01):**
1. **Chia đoạn theo ngôn ngữ (`LanguageSegmenter`, ĐÃ LÀM LẠI theo từ — Manh sửa 2026-12-01, đẩy cùng đợt với bản sửa lỗi biên dịch #444):** bản đầu gom token theo câu (commit `c5024d9b`) — SAI vì từ Anh trong câu Việt vẫn đọc bằng giọng Việt. Bản hiện tại nhận diện từng TỪ bằng `LanguageDetector.detectWithConfidence` (hints, KHÔNG constraints — xem trên); gom các từ liên tiếp cùng ngôn ngữ thành 1 đoạn (run) — vd "Tăng Quality, Gratitude, giảm Envy." thành 4 đoạn; từ nào không chắc thì giữ giọng từ trước (từ đầu tiên thì dùng giọng fallback); đoạn cùng ngôn ngữ kề nhau thì gộp thành 1 đoạn (giữ nguyên khoảng trắng giữa các từ trong text của utterance). Detector đã xử lý tốt dấu tiếng Việt nên không cần shortcut riêng cho từ có dấu. (Bước 2-3 không đổi — provider + driver đã nói theo đoạn, chỉ đổi ranh giới đoạn từ câu thành chuỗi từ.)
2. **Provider nói nhiều utterance (`speakSegmentsWithWordTracking`, ĐÃ LÀM — đẩy cùng đợt với bước 3-4, chờ CI cuối):** thêm vào protocol `TTSProvider` + `AppleTTSProvider` — 1 utterance mới cho mỗi đoạn (mỗi đoạn 1 giọng + tốc độ riêng của ngôn ngữ đó, mang trong `TTSSpeechSegment`), **xếp tất cả vào hàng đợi ngay từ đầu** trên 1 synthesizer duy nhất, độ trễ 0; delegate mới (`SegmentSpeechDelegate`) nhận diện utterance nào đang nói qua `ObjectIdentifier(utterance)` → báo `(segmentIndex, range)` cho từng từ, và chỉ kết thúc khi utterance CUỐI CÙNG xong (các utterance chạy theo thứ tự hàng đợi); dừng giữa chừng thì `stopSpeaking` hủy cả hàng đợi. Provider khác dùng bản mặc định: nói từng đoạn nối tiếp nhau (vẫn đủ từ, chỉ không mượt bằng).
3. **Nối `TTSDriver` (ĐÃ LÀM — đẩy cùng đợt với bước 2+4, chờ CI cuối):** driver chia đoạn bằng `LanguageSegmenter` từ token hiện tại, nói qua đường multi-utterance mới của coordinator; vị trí từ báo về được cộng thêm vị trí bắt đầu của đoạn rồi map lại thành token qua `TokenIndexMap` (dùng lại helper `tokenIndex(forUtteranceRange:baseLocation:)`). Text 1 ngôn ngữ thì chỉ có 1 đoạn — hành vi y như hiện tại. Pause/stop giữ nguyên (dừng synthesizer, resume chia lại đoạn từ token đang dừng).
4. **Highlight Basic Reading (ĐÃ LÀM — đẩy cùng đợt với bước 2-3; Tests #448 XANH):** chỉ 1 tích **"Highlight current text"** (đổi tên từ "Highlight current word" 2026-12-02 theo ý Manh — tên cũ dễ hiểu lầm là chỉ tô 1 từ; property `highlightCurrentText`, key `rsvpHighlightCurrentText`, chuỗi key lưu trữ giữ nguyên `transpeek_rsvpHighlightCurrentWord` để tích không bị reset lại lần nữa) — bật thì tô từ hiện tại + câu/cụm theo đúng màu + lớp đang bật trong Settings (`Style2ReadingPage` vẽ mỗi từ là 1 `AttributedString` riêng với `backgroundColor` — không dùng `Text` + `background()` vì `background()` trả về `some View`, không nối lại được thành `Text`, lỗi biên dịch Tests #447; nền màu lấy từ `HighlightColors` ở độ mờ 0.30; từ thắng câu, câu thắng cụm; khoảng trắng giữa 2 từ cùng câu/cụm cũng tô màu của câu/cụm đó để dải màu liền 1 mạch — bản đầu chỉ tô từng từ nên highlight bị phân mảnh, Manh báo khi test live 2026-12-02; **lớp block BỎ trong reader** vì block là cả bài, tô hết thì loang cả trang), thay nền line cũ (`Color.accentColor.opacity(0.18)`); KHÔNG thêm 6 tích từng lớp trong Read (trùng với 6 tích đã có trong Settings, 2 chỗ điều khiển 1 thứ dễ lệch). Chưa có unit test cho view (logic vẽ thuần hiển thị) — kiểm chứng bằng CI biên dịch + Manh test live xem highlight có nhảy đúng từng từ không.

**Đường trên trang (ĐÃ LÀM — Manh duyệt 2026-12-02, sau khi test live bản 448 thấy icon float chưa đổi giọng):** `SpeechPlayer.startTask()` chia text thô thành đoạn bằng `LanguageSegmenter` (dựng `TokenIndexMap` từ text — chỉ dùng tokens, wpm/chunkSize mặc định vì segmenter không đọc slides/lines), nói qua `speakContinuousSegments` của coordinator; vị trí từ báo về được cộng thêm vị trí bắt đầu của đoạn + offset của tail để map về đúng tọa độ cả khối (highlight trên trang + pause/resume giữ nguyên). Controller không đổi (vẫn gọi `play(text:language:)` như cũ). Text 1 ngôn ngữ chỉ có 1 đoạn — hành vi y như trước.

### Quy tắc chi phí cloud — đừng xài phí tiền user (BYOK)

- Cloud TTS là Pro, BYOK: user nhập API key của họ (vd Azure), **Azure tự tính và tự thu tiền user trực tiếp** — app không thấy hóa đơn, không thu tiền API, nên **app KHÔNG cần tính token/phí**. App chỉ cần: chỗ nhập key (lưu vào Keychain), gọi API bằng key đó, và báo lỗi rõ khi key sai / hết quota / mất mạng.
- **Azure tính theo ký tự, không phải token như LLM** — nên khi làm mục (2) prefetch, **chỉ tổng hợp trước 2–3 part sắp tới, đừng tổng hợp cả cuốn sách 1 lúc**. User mới nghe 1 trang mà app đã tổng hợp hết thì phí tiền của họ. Prefetch càng ít thừa càng tốt.

### On-device vs cloud + nhận diện theo TỪ (chuẩn bị trước, Manh 2026-12-01 — sửa lại cùng ngày: theo TỪ, không theo câu)

### Nhận diện theo TỪ, không theo câu (Manh SỬA LẠI 2026-12-01 — đảo quyết định chia theo câu ở trên)

**SỬA LẠI: chia đoạn theo TỪ (chuỗi từ liên tiếp cùng ngôn ngữ), KHÔNG theo câu, KHÔNG theo đoạn văn.** Quyết định "chia theo câu" trước đây (ghi ở trên) đã SAI ở 1 điểm: 1 câu trộn 2 ngôn ngữ thì đọc hết bằng 1 giọng — từ Anh trong câu Việt sẽ đọc bằng giọng Việt, mà **giọng Việt thuần đọc từ Anh sai phát âm, nghe khó chịu** (vd "Tăng Quality, Gratitude, giảm Envy." — "Quality/Gratitude/Envy" đọc bằng giọng Việt nghe sai lè). Manh chốt: **từ Anh chèn trong câu Việt PHẢI nói giọng Anh.** Cái giá là đổi giọng giữa chừng 1 câu sẽ nghe rõ tiếng khựng (ngắt ngữ điệu ở ranh giới đoạn, theo tra cứu ở trên) — nhưng cái khựng đó chấp nhận được, vì đọc sai phát âm còn khó chịu hơn.

**Cách làm:** nhận diện từng TỪ bằng `LanguageDetector.detectWithConfidence` (hints, KHÔNG constraints — như cũ); gom các từ liên tiếp cùng ngôn ngữ thành 1 đoạn (run) — vd "Tăng Quality, Gratitude, giảm Envy." thành 4 đoạn: [VI "Tăng"] [EN "Quality, Gratitude,"] [VI "giảm"] [EN "Envy."]. Từ nào nhận diện không chắc thì giữ giọng từ trước (kế thừa); từ đầu tiên không chắc thì dùng giọng fallback. Detector đã xử lý tốt dấu tiếng Việt nên không cần shortcut riêng cho từ có dấu. **Kiểm chứng bằng mẫu test live Manh gửi 2026-12-01** (3 đoạn hạnh phúc / bạn đời / NUTRITION+ — lưu ở `test-sample-mixed-vi-en.txt` trong thư mục làm việc): nghe 2 điểm — (a) chỗ "Hope you enjoy" ở cuối chuyển Việt → Anh có mượt không, (b) các câu chèn từ Anh ("Tăng Quality, Gratitude, giảm Envy.", "manly", "bro"...) có chuyển đúng sang giọng Anh không.

**Các mức chia (để khỏi lẫn từ — Manh hỏi 17:03):** từ thô nhất tới nhỏ nhất là: **Block text (khối văn bản)** = toàn bộ text đang đọc (1 khối hover / 1 bài trong reader) → **Paragraph (đoạn văn)** = nhóm câu, cách nhau bằng dòng trống/thụt đầu dòng (trong hệ highlight của app gọi là Cluster, tiếng Việt gọi là "cụm") → **Sentence (câu)** = tới dấu `.` `!` `?` → **Phrase (cụm từ)** = nhóm từ trong 1 câu (vd "chất lượng sống") — app hiện không tách mức này → **Word (từ)** = 1 token. "Đoạn" trong câu hỏi của anh có thể hiểu là paragraph hoặc sentence — nhưng giờ dùng **từ (mức nhỏ nhất)** nên không còn lẫn nữa: từ nào ngôn ngữ nào thì giọng đó, bất kể nó nằm trong câu/đoạn nào.

**Bước 2-3 (provider + driver) KHÔNG đổi:** provider đã nói theo đoạn (mỗi đoạn 1 utterance, 1 giọng), driver đã chia đoạn bằng segmenter — chỉ đổi ranh giới đoạn từ câu thành chuỗi từ. Bước 1 (`LanguageSegmenter`) đã làm lại theo từ (đẩy cùng đợt với bản sửa lỗi biên dịch #444).

### Giọng cloud song ngữ/đa ngữ — ngoại lệ duy nhất KHÔNG cần chia đoạn (Manh 2026-12-01)

**Ngoại lệ duy nhất không cần detector hay switch giọng: giọng AI đời mới đọc được 2–3 ngôn ngữ trong 1 mạch** (vd Speechify có 1 giọng đọc ngon 2 ngôn ngữ / đa ngôn ngữ, không cần switch — giọng tự chuyển ngôn ngữ bên trong, nghe chuẩn luôn 1 mạch). Đây là giọng cloud (Pro, BYOK) — chưa có, làm sau.

**Luồng xử lý khi làm tới giọng này:** driver cần biết giọng đang dùng có phải giọng đa ngữ không (vd cờ `isMultilingual` trên provider/giọng) — nếu PHẢI thì **bỏ qua hẳn bước chia đoạn (segmenter)**, gửi cả text làm 1 utterance duy nhất với giọng đó, không detector, không switch, không chia utterance. Nếu KHÔNG phải giọng đa ngữ thì đi đường chia đoạn theo từ như trên. Quyết định này nằm ở driver (chọn đường đi theo loại giọng), không nằm ở segmenter — segmenter chỉ chạy khi giọng là đơn ngữ. Ghi chú để khi làm cloud Pro thì nhớ: đừng bắt giọng đa ngữ đi qua segmenter (vừa thừa, vừa phá mạch đọc liền của nó).

**On-device TTS (Apple, đang dùng — miễn phí, offline):**
- Không tốn tiền, không cần mạng, không tính theo ký tự. Giọng đọc tới từ nào thì biết ngay qua delegate hệ thống (`willSpeakRange`) — word tracking miễn phí, không cần tổng hợp trước.
- Hạn chế: giọng không tự nhiên bằng giọng AI cloud; giọng phải cài sẵn trên máy (chưa cài thì im lặng/fallback); không có word timing cho text đã tổng hợp trước (vì tổng hợp trực tiếp lúc đọc).
- Auto-switch làm được ngay bằng multi-utterance (Lớp 2 đang làm): mỗi đoạn ngôn ngữ là 1 utterance, 1 giọng, xếp hàng đợi trước.

**Cloud TTS (Azure, Pro, BYOK — chuẩn bị cho sau):**
- Giọng neural tự nhiên hơn nhiều. Tính phí theo ký tự đã tổng hợp (user trả Azure trực tiếp, app không thấy hóa đơn).
- Word tracking cần part + timepoints: tổng hợp trước từng part, lấy timepoints = vị trí từng từ theo thời gian (không có delegate báo từ trực tiếp như on-device).
- Text trộn ngôn ngữ thì mỗi đoạn ngôn ngữ là 1 lần tổng hợp riêng — tổng ký tự thì như nhau (chỉ chia nhỏ ra), không tốn thêm ký tự, chỉ thêm lần gọi API.

**Cách giảm phí cloud (chuẩn bị trước khi làm):**
1. **Chỉ tổng hợp 2–3 part sắp tới** (prefetch giới hạn) — đừng tổng hợp cả cuốn sách. Đây là cách giảm phí chính: tiền chỉ tính trên ký tự ĐÃ tổng hợp, nên đừng tổng hợp đoạn user chưa nghe tới.
2. **Cache audio + timepoints theo hash của text** (text + giọng + tốc độ): đọc lại cùng đoạn thì dùng lại bản đã tổng hợp, không tổng hợp lại, không tốn thêm ký tự.
3. **Chỉ tổng hợp khi user thực sự bấm Play** (không tổng hợp trước khi user nghe); dừng giữa chừng thì hủy part đang tổng hợp dở, không tổng hợp tiếp.
4. **Part càng nhỏ thì càng ít lãng phí khi user dừng sớm** (part lớn mà user dừng giữa chừng thì số ký tự đã tổng hợp trong part đó vẫn tính tiền) — nhưng part quá nhỏ thì nhiều lần gọi API; chọn size part theo câu/đoạn ngắn, cân bằng 2 đầu này khi làm thật.
5. **Cho user chọn giọng theo tier giá** (giọng neural đắt hơn giọng standard) + ghi chú rõ trong UI, để user tự cân đối chất lượng/tiền — app không tự chọn giọng đắt thay user.

## Liên kết

- [Speech Player](SPEECH_PLAYER.md) — luật loa play/pause/resume, pause giữ highlight, hết unit gỡ highlight
- [Speech Engine](SPEECH_ENGINE.md)
- [Float Icon UX](../UI/UX_DESIGN/FLOAT_ICON_UX_SPEC.md)
- [Kế hoạch thử nghiệm bước 2 (overlay trên trang)](../RESEARCH/tts-speechify-naturalreader/step2-trial-plan.md)
- [Khuyến nghị TTS](../RESEARCH/tts-speechify-naturalreader/recommendation.md) — §3 highlight 2 lớp câu/từ, word-range miễn phí trên macOS, Windows không có word callback
- [RSVP report](../RESEARCH/tts-speechify-naturalreader/rsvp-report.md) — §6.5 dấu phẩy ngắt nhịp (hướng tách utterance theo cụm-câu)
