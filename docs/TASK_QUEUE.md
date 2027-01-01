# Task Queue (bản nháp)

> Trạng thái: **bản nháp** — việc đang làm / chờ. Cập nhật dần khi xong hoặc có việc mới.
> Ghi rõ session + repo cho mọi mục nợ (quy tắc 17/11: tránh áp nhầm sang repo khác).
> Cập nhật lần cuối: **2026-12-12** (hybrid auto-switch candidate set + diagnostics logs + Auto-play spec).

## ĐANG LÀM

- [ ] **Hybrid auto-switch + sequence-scored port** (mac — TransPeek, branch `feature/autoswitch-candidate-set`, Manh approved 2026-12-12) — hybrid candidate set + `reading.log` diagnostics green in Tests #489 (kept as comparison checkpoint); sequence-scored scoring ported from proven Windows rules (evidence scorer + detector hypotheses + Viterbi path + log margin/evidence) in small commits; Tests #492 live-tested 2026-12-15 (team/Envy + vinh danh/sang giao misses); fastText evidence ported from Windows #426 with on-demand model download + Settings row; waiting for CI and Manh live test on the compact sample before merge. Listening-languages limit/disable UI remains a separate follow-up.
- [ ] **Local TTS VieNeu Nano in-app** (mac — TransPeek, branch `feature/tts-local-engine`, 2026-12-26): Nano 11 voices, Hữu Quân default + Mỹ Duyên enabled, bundled signed ONNX Runtime/sea-g2p, pinned ~350 MB model/data download, Speak/Read wired through existing player/highlight. Awaiting CI green + Manh live test; do not merge before test.

## CHỜ MANH

- [ ] **Two speakers + Try Now live test** (mac — TransPeek, branch `feature/rest-window-speed`, Manh 2026-12-18): Reminder speaker/speed in the Focus & Rest card vs Read speaker on the Read Lite waiting screen, Try Now both rows, reminder-in-Lite uses the reminder profile, Read speaker syncs live across waiting screen/Lite/Full incl. mid-read. Merge only after Manh's live test. Spec: `FEATURES/FAST_READ.md` §10.1.

- [ ] **Link từ điển** — Manh đang tự sưu tập, sẽ gửi 1 thể; CHỈ sửa khi Manh nói "bắt đầu fix". Sửa cả 2 repo (mac + Windows), gộp 1 commit + tự theo dõi CI.
- [ ] **Doc UI/UX** — `SETTINGS.md` và `SETTING_UX.md` CHƯA VIẾT; các doc còn lại cập nhật dần khi hoàn thiện hoặc Manh yêu cầu.
- [ ] **Dictionary WKWebView (mac — TransPeek, nhánh `feature/dictionary-wkwebview`, Manh duyệt 21/12/2026)** — module riêng `Sources/Dictionary/`, 3 mode: In popup browser (mặc định, khung nổi nhỏ 500×610 cạnh panel, Back/close/Esc đóng, click ngoài tạm giữ mở) / In app (thay tạm tab giữa) / In browser. Chờ CI xanh + Manh test live 5 trang mặc định trước khi gộp. Spec: `docs/RESEARCH/dictionary-in-panel/report.md` §4.8–4.9.
- [ ] **Quick panel / instantly translate (mac — TransPeek, Manh frame 2026-12-22, built 2026-12-22 same branch feature/dictionary-wkwebview, awaiting CI green + Manh live test)** — select text inside dictionary In popup browser / In app shows small blue Quick panel translating selected sentence; one source only (first enabled in main panel, no separate setting); separate reusable module, light connection from dictionary WKWebView selection; size/design from measured ENVI BLUE hover panel 2026-12-22 corrected (dịch nhanh khi di chuột: max-width 200, height auto, light blue #e6f9ff, black 14px centred text, padding 4x8, radius 4, backdrop blur 15, chat-bubble arrow #b3ecff bottom-centre pointing down at selection across 6.4px gap (placement top), flips to top edge pointing up when panel flips below, tracks selection centre clamped within panel width, colour matches panel edge/background blend; above cursor/selection; white 450px selection panel tra cứu khi bôi đen explicitly NOT the model; activation still select-text, no hover yet; flexible sizing learned §5.3.1: shrink-to-fit width to 200 max, line-driven height, flip above/below, fade .15s; ours adds max-height+scroll and long-word break; content = translated target text ONLY like ENVI blue panel (Manh correction 2026-12-22: no source line, no speaker/copy/close row, no dictionary-links row)); NO switch-to-full-panel button for now (hide/show logic of two panels + dictionary WebView not yet thought through; panel-style/switch deferred only); close by click outside/Esc/deselect. Spec+UX: `docs/RESEARCH/dictionary-in-panel/report.md` §5.
- (trống — các mục CI341 cũ đã đóng 09/12/2026; việc đang làm hiện tại xem chat mac + `MASTER_PLAN.md` §4).

## NỢ / LÀM SAU

- [ ] **Auto-play source / translation** (mac — TransPeek, spec only, Manh 2026-12-12) — port the Windows two-toggle behavior as an opt-in accessibility/hands-free feature; keep both toggles together in Audio/TTS Preferences first, move the group to an Accessibility section/tab later only if enough accessibility controls exist. Spec: `docs/FEATURES/SPEECH_PLAYER.md` §2.
- [ ] **Quick panel / instantly translate (mac — TransPeek, Manh frame 2026-12-22, planned, awaiting frame approval before code)** — select text inside dictionary In popup browser / In app shows small blue Quick panel translating selected sentence; one source only (first enabled in main panel, no separate setting); separate reusable module, light connection from dictionary WKWebView selection; size/design from measured ENVI BLUE hover panel 2026-12-22 corrected (dịch nhanh khi di chuột: max-width 200, height auto, light blue #e6f9ff, black 14px centred text, padding 4x8, radius 4, backdrop blur 15, chat-bubble arrow #b3ecff bottom-centre pointing down at selection across 6.4px gap (placement top), flips to top edge pointing up when panel flips below, tracks selection centre clamped within panel width, colour matches panel edge/background blend; above cursor/selection; white 450px selection panel tra cứu khi bôi đen explicitly NOT the model; activation still select-text, no hover yet; flexible sizing learned §5.3.1: shrink-to-fit width to 200 max, line-driven height, flip above/below, fade .15s; ours adds max-height+scroll and long-word break; content = translated target text ONLY like ENVI blue panel (Manh correction 2026-12-22: no source line, no speaker/copy/close row, no dictionary-links row)); NO switch-to-full-panel button for now (hide/show logic of two panels + dictionary WebView not yet thought through; panel-style/switch deferred only); close by click outside/Esc/deselect. Spec+UX: `docs/RESEARCH/dictionary-in-panel/report.md` §5.

- [ ] **2 lỗi CI341 (ghi 22/11 — trạng thái chưa rõ, KIỂM TRA LẠI code hiện tại trước khi làm, đừng làm theo mô tả cũ)** (mac — TransPeek): (1) Style 1 Full — bấm/bôi đen chữ context thì thành ô scroll (cần component `NonScrollingSelectableText` tự chế); (2) Style 2 — vuốt lên thành cuộn thay vì chỉnh font. Đã trình khung, chờ anh bấm Ok (từ 22/11, chưa rõ đã duyệt/sửa hay chưa).
- [ ] **Timer fallback for highlight (mac — TransPeek, Manh 2026-12-04, do AFTER release v0.1.17 — present a frame before building)** — learn the Windows two-layer design as a FALLBACK, not a replacement: keep voice-callback highlight as the primary (word-accurate); add a timer fallback layer that highlights when no word callback arrives for a while, re-syncing to the absolute position when callbacks return; choose the driver DYNAMICALLY mid-read instead of once at the start. Apply the pointer-merge rules (timer is the only continuous writer, snap FORWARD only, never past the current segment boundary, all updates on one thread, pause freezes the pointer, stop increments the epoch). Manh's 3 optimization criteria are the acceptance criteria. Details: `docs/FEATURES/TTS_WORD_SYNC_HIGHLIGHT.md` §7 (Timer fallback).
- [ ] **Component chung cho phím/focus của read** (mac — TransPeek, làm SAU khi release v0.1.11 xong, Manh 03:04) — 1 component chung cả Full + Lite, quy tắc "read phát → mặt read thành cửa sổ chính + lấy focus ngay → Space ăn ngay". Đã ghi doc `FAST_READ.md` §11.
- [ ] **Lẻ gộp: Style 2 vuốt ngang hơi chậm** (mac — TransPeek, chờ đủ 3-4 món) — 1 dòng/100pt → ~50pt/dòng, chỉ Style 2.
- [ ] M4: ElevenLabs + VieNeu + nút tải engine ngoài.
- [ ] M5: phát hành (signing/notarize, Sparkle, dọn nợ).
- [ ] Link release notes trong Settings → About (còn thiếu).
- [ ] Nút RSVP cạnh loa trong output — chưa chốt lại.
- [ ] **Loa ở cửa sổ nghỉ** (mac — TransPeek, Manh 23/11) — thêm nút loa vào cửa sổ nghỉ (Rest window) để nghe thay vì đọc lúc nghỉ mắt; hiện cửa sổ nghỉ không có TTS coordinator nên nút loa ẩn. Làm sau (chưa có lịch).
- [ ] **Loa nhớ trạng thái chung của read** (mac — TransPeek, Manh 23/11) — 1 trạng thái loa chung cho Full + Lite, lưu bền (mặc định lần đầu vẫn TẮT); thay thế quyết định 21/11 (mỗi mặt giữ riêng). Làm sau.
- [ ] **Gộp speed audio vào WPM** (mac — TransPeek, Manh 23/11, làm sau, chưa có lịch) — 1 control tốc độ chung, không để 2 slider riêng (Speed 0.6x–4x + WPM); bảng quy đổi cần chốt lại khi làm (vd anh đưa: 100-0.1x, 200-1.5x).

## ĐÃ ĐÓNG

- [x] **CI341** (mac — TransPeek, đóng 09/12/2026) — Tests run cho commit `f50688aa` (gộp Style 2 select + Lite focus + context no-scroll) đã chạy xong từ 22/11; các sửa trong đó đã ship qua v0.1.11/v0.1.12 (23/11), hiện tại v0.1.17.
- [x] **Test CI341 → release v0.1.11** (đóng 09/12/2026) — v0.1.12 đã publish 23/11, hiện tại v0.1.17.
- [x] Tesseract OCR fallback (PR #10, 21/11) — Tesseract chỉ Apple Silicon, 34 ngôn ngữ.
- [x] Speaker Option B + Style 2 (PR #9, 21/11) — TTS liên tục + word-sync.
- [x] Block-text detection (PR #8, 21/11) — hover block text → icon float.
- [x] Nhánh `m2-m3-tts-ocr` — Manh chốt bỏ (17/11 ~02:52), PR #1 đóng không merge.
- [x] Ký CI bằng cert tự ký 'TransPeek Self-Signed 100Years' — đã lên main (11/11).

## Liên kết

- [Trạng thái dự án](PROJECT_STATE.md)
- [Log thay đổi theo ngày](CHANGELOG.md)
- [Lộ trình](MASTER_PLAN.md)
- [Panel UX](UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md)
