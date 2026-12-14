# Research

> Thư mục chứa các báo cáo nghiên cứu (research) làm cơ sở cho quyết định của dự án.
> Mỗi nghiên cứu một thư mục riêng, có `report.md` (+ `notes/` nếu có).
> Kết luận đã chốt từ research thì ghi vào `SPEC-v0.1.md` / doc tính năng liên quan —
> thư mục này giữ bằng chứng, không phải nơi ra quyết định.

## Quy ước

- Một nghiên cứu = một thư mục: `docs/RESEARCH/<ten-nghien-cuu>/report.md`.
- Ghi rõ ngày nghiên cứu, nguồn, và những gì **chưa xác minh**.
- Khi Manh chốt hướng từ research, cập nhật doc liên quan trong cùng đợt,
  và ghi link tới báo cáo.

## Nghiên cứu đã có

- **`transpeek-panel-sizing/`** (16/11/2026) — Panel macOS: hành vi co dãn
  (input / output / snap-back / khung). Báo cáo gốc viết cho mac, có đối chiếu Windows.
  Cơ sở cho thiết kế panel chung mac + Windows chốt 16/11.
- **`tts-speechify-naturalreader/`** (16/11/2026, cập nhật chốt 17/11) — TTS: 5 báo cáo
  (Speechify, NaturalReader, ENVI, RSVP, panel nhiều tab + break) + `recommendation.md`
  + `step2-trial-plan.md` (kế hoạch thử nghiệm bước 2, chốt 24/11/2026).
  Kết luận: tích hợp native phần lớn; **Model B KHÔNG làm (chốt 17/11)**; RSVP vào theo
  thứ tự Option/Alt-click → chuột phải icon → nút trong panel dịch → menubar/tray →
  shortcut fallback + toggle; view đọc RSVP giữ cả 2 phương án (tab dãn / panel riêng),
  quyết ở prototype. SwiftRead đã đọc source thật (.crx 6.11.2 + 5.9.2).
  Xem `FEATURES/SPEECH_PLAYER.md`. (Thư mục `src/` chứa source extension + audio mẫu
  ~92MB KHÔNG đưa vào repo — chỉ đưa 6 báo cáo .md; source gốc còn ở workspace.)
- **`transpeek-windows-packaging-signing/`** (15–16/11/2026) — **Windows-specific:**
  đóng gói / ký / Store / update / TTS nhanh cho bản Windows. Kết luận: Velopack cho
  0.1.4; SignPath Foundation $0; Store cá nhân miễn phí; Edge TTS không có API công khai.
  Đưa vào đây để 2 repo chung 1 kho research; quyết định Windows xem
  `TranManhTuanLabs/TransPeek-Windows`, `docs/MASTER_PLAN.md`.
- **`avspeechsynthesizer-voice-switch/`** (01/12/2026) — TTS: đổi giọng giữa chừng bằng
  `AVSpeechSynthesizer` có bị giật/khựng không (phục vụ auto-switch lớp 2). Kết luận:
  mượt nếu xếp tất cả utterance vào hàng đợi ngay từ đầu + cắt ở ranh giới câu; Apple
  không cam kết mượt tuyệt đối (không có số đo chính xác, phải nghe thử thật); đổi giọng
  không có tiếng tách, chỉ nghe như đổi người đọc; highlight từng từ chạy được theo
  từng utterance. Xem `FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md` §7.
- **`qr-barcode-scan/`** (07/12/2026) — Quét mã QR/barcode ngay trên máy tính:
  qr-snip chỉ quét QR trong tab trình duyệt (jsQR), code không tái dùng được;
  TransPeek mac + Windows chụp vùng màn hình + OCR được nhưng chưa decode mã nào.
  Khuyên nên thêm quét mã, dùng lại phím chụp ⌥S, detect trước/song song OCR;
  mac dễ (Vision `VNDetectBarcodesRequest`), Windows dễ–trung bình (ZXing.Net).
  Chưa có quyết định của Manh.
- **`grammar-checker/`** (08/12/2026) — Grammar checker trong panel dịch: Grammarly
  không nhúng được (Text Editor SDK ngừng 01/2024, không có public API, cloud-only)
  nên chỉ học UX; engine là Harper (open-source, offline, Rust, chỉ check tiếng Anh,
  nhúng qua `harper-ls` LSP). Kiểm tra text gốc tiếng Anh; nút bật/tắt để riêng cạnh
  dấu tích trạng thái; card ghim cuối list; khi tắt hiện header xám. Phụ lục §8:
  extension Grammarly (gạch chân lớp overlay riêng, widget chữ G góc field).
  Manh prefer gạch chân sóng đỏ trong ô input, chi tiết tính sau.
  Chưa có quyết định của Manh.
- **`dictionary-in-panel/`** (08/12/2026) — Dictionary lookup inside the panel:
  the 2 files Manh sent turned out to be Chrome extensions (.crx), not APKs
  (Lookup v1.2, All-in-One v1.1.0); neither measures web content height
  (Lookup: fixed 83% height ratio; All-in-One: fixed 500×610,
  user-configurable) — the in-panel WebView fills the panel at its current
  size. Plan: in-app WebView as default (WKWebView mac / WebView2 Windows),
  external browser kept as a choice; dictionary temporarily replaces the
  center tab's content (no new dot, Back top-left restores the translation);
  lookup session ends on any exit (Back, swipe, panel hiding); center dot
  stays lit, right dot never lights. Open-mode picker in the Dictionary tab
  in Settings. Layout decided by Manh 08/12/2026; build only when he says so.
  The APK analysis stays in the SeeLess report
  (`TranManhTuanLabs/SeeLess-AI-Speech`, `docs/RESEARCH/BAO-CAO-TU-DIEN-APK.md`).
- **`screenshot-capture/`** (09/12/2026) — System screenshot trigger + scrolling
  capture + Fullscreen Translator (joint doc): ctdoshot (MIT, Swift 5.9, macOS 13+) does region/fullscreen/window/
  scrolling via ScreenCaptureKit in-process; scrolling = synthetic CGEvent
  wheel scroll + 250 ms settle + re-capture + stop-on-identical + grayscale
  row-MSE overlap stitch. No public API invokes the system screenshot
  toolbar (Cmd+Shift+5) — closest are `screencapture -i -U` (the real system
  crosshair + toolbar) and `SCContentSharingPicker` (Apple's recommended
  picker); synthesizing the shortcut via `CGEventPost` is not built on
  (Accessibility-gated, sandbox-blocked, unverified). Plan: ScreenCaptureKit
  in-app (window/screenshot), SCStream + AVAssetWriter (video), ctdoshot's
  scroll loop (scrolling); no new permissions (Screen Recording +
  Accessibility already required). Entry point decided by Manh 09/12/2026:
  menubar → submenu (window capture, screenshot, video recording, scrolling
  capture). §7 adds the Fullscreen Translator (Google Lens-style, 1 click
  menubar → submenu: whole-screen capture → OCR with word boxes → translate
  per paragraph → overlay at the exact positions, white/gray background
  hiding the original). Verdict: feasible, self-written on TransPeek's
  existing capture + OCR + translate + overlay pieces; hard parts are text
  fitting and overlay staleness (dismiss-on-change in v1). Planned, no
  build decision yet.
- **`autoswitch-language-id/`** (14/12/2026, quyết định chốt 15/12) — Auto-switch language
  identification: the hand-added English word list (Windows #419) does not
  scale and Manh rejected patchwork additions. Decided: fastText lid.176
  (917 KB) as one capped per-word evidence source inside the existing
  sequence scoring/Viterbi, replacing only the hand-added list;
  diacritic/script evidence + context stay to override its reverse errors
  (vinh/danh, cảm/thấy/khá). Order: Windows spike measures quality first
  (branch `feature/fasttext-evidence-spike`), Mac measures with the real
  `reading.log`, Android uses ML Kit first; wherever native evidence
  loses, the same source is ported. Packaging: download the model on
  demand like OCR data, never bundled (CC BY-SA 3.0 allows commercial
  use/selling Pro; obligation attaches to the model file only).
  Self-training is fallback only. §8 records the 15-repo `tts-service`
  sweep + Voicebox; §9 is the consolidated design.
- **`swiftread-wpm-speed-steps/`** (15/12/2026) — SwiftRead APK real
  speed↔wpm step table read off the UI by Manh: 1x = 150 wpm, step
  10 wpm, cap 700 wpm. TransPeek-Windows highlight timer base measured
  from real logs is 195 wpm at 1x (Build #418), so copying the table
  wholesale would lag the voice; borrow the step shape only. Decision
  pending: own wpm steps + speed equivalence vs SwiftRead milestones.

## Liên kết

- [Lộ trình](../MASTER_PLAN.md)
- [Bản đồ docs](../STRUCTURE_MAP.md)
- [SPEC v0.1](../SPEC-v0.1.md)
