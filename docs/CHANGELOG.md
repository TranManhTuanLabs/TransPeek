# Changelog — TransPeek (mac)

> Log thay đổi theo ngày, mới nhất lên đầu. Mỗi mục 1–2 dòng: ngày + commit + CI + thay đổi.
> Ảnh chụp nhanh tình hình hiện tại: `PROJECT_STATE.md`.

## 2026-12-31

- Branch `feature/tts-local-engine`: fix VieNeu final-consonant pronunciation (“mắt” read as “má” on #551) — phoneme encoding now iterates Unicode scalars like the official pipeline, so `t̪` keeps both `t` and the combining dental mark instead of dropping the whole grapheme; a future multi-scalar tokenizer fails loudly at load.
- Branch `feature/tts-local-engine`: fix the #548 Play sample/Speak crash at its root — `constants.npz` is ZIP64 (local sizes `0xFFFFFFFF`, real sizes in extra field `0x0001`), and the NPZ reader treated the sentinel as a 4 GB copy length; it now parses ZIP64 sizes with full bounds checks and returns an error instead of crashing. Also harden local preview: serial native load/synthesis on a 16 MB-stack thread, coalesced first load, unload waits for synthesis, C bridge null/bounds/NaN guards, preview falls back to the official sample with the real error shown.
- Branch `feature/tts-local-engine`: fix VieNeu online preview — voice pages now expose a relative `/api/.../sample` path, so Play sample before model download works again without downloading the model; Adam page slug corrected to `adam-2`.

## 2026-12-26

- Branch `feature/tts-local-engine`: VieNeu v3 Nano in-app like Windows — bundled signed ONNX Runtime + sea-g2p, pinned model/data download, Hữu Quân default + Mỹ Duyên enabled, full 11-voice preview, Speak/Read wired through existing player/highlight. Awaiting CI green + Manh live test before merge.

## 2026-12-19

- Branch `feature/rest-window-speed`: Read speaker is one shared state across the Read Lite waiting screen, Read Lite and Full window, syncing immediately on already-open surfaces incl. mid-read (Windows #445 parity, supersedes no-live-sync). Spec: `FEATURES/FAST_READ.md` §10.1.
- Branch `feature/dictionary-wkwebview`: mobile Safari user agent for responsive dictionary pages, Back walks web history with X closing to translation, bordered Back/X buttons like Windows, media pauses on close/switch, persistent dictionary cookies with header settings menu (mobile/desktop identity, clear data), custom 3pt horizontal scrollbar always visible below favicons, tab swipe locked only over dictionary content (title/header still switch) (#560 feedback).
- Branch `feature/dictionary-wkwebview`: open-mode selector popover clicks now count as inside the panel even when unpinned (shared popover-window tracker, #557 feedback); In app dictionary starts directly below the TransPeek title with slogan/hint covered; horizontal tab swipe is locked while the in-app dictionary session is open, like Read Lite.
- Branch `feature/dictionary-wkwebview`: fixed `DictionaryBarView` argument order in the in-app bottom bar (`onOpenInApp` before `activeLinkName`) after Tests #550/#556 compile failure.

## 2026-12-30

- Branch `feature/dictionary-wkwebview` (local, unpushed): temporary F1 Finder-blue glass app icon copied byte-for-byte from `feature/tts-local-engine` (same as Windows main) — `AppIcon.icon` asset + 10 classic appiconset PNGs, git blob hashes verified against source.
- Branch `feature/dictionary-wkwebview` (local, unpushed): Open in app dictionary header shows the X close button at the right end of the Back row (`showsClose: true`); X ends the session and returns to translation like Back (#541 feedback).
- Branch `feature/dictionary-wkwebview` (local, unpushed): Open in app dictionary header shows the same main pin button (shared `coordinator.isPinned` state) as a shortcut left of Back; popup browser unchanged (#541 feedback).
- Branch `feature/dictionary-wkwebview` (local, unpushed): Open in app dictionary fills the whole panel below the TransPeek title with the dictionary link bar pinned at the bottom (SeeLess Android parity); switching link keeps the looked-up text and loads in the same session/web view, cancelling the old load; session still dies on Back/tab change/new text/panel hide (#541 feedback).
- Branch `feature/dictionary-wkwebview` (local, unpushed): dictionary popup browser shows immediately on link click (`hidesOnDeactivate = false` + `orderFrontRegardless`); before, NSPanel hid it while the accessory app was inactive until Settings activated the app (#541 feedback).
- Branch `feature/dictionary-wkwebview` (local, unpushed): dictionary favicon row scroll indicator reverted to the old stable style like main (`showsIndicators: false`) — hidden, only flashes while swiping horizontally, no reserved strip below the favicons (#541 feedback).
- Branch `feature/dictionary-wkwebview` (local, unpushed): open-mode selector opens on 300 ms hover dwell like Windows (click immediate, leaving cancels), with a clear checkmark + semibold on the selected mode (#541 feedback).
- Branch `feature/dictionary-wkwebview` (local, unpushed): Quick panel chat triangle (#b3ecff) now shows in both flips — fixed top-leading anchor so the arrow is no longer offset outside the panel when the bubble sits above the selection (#541 feedback).

## 2026-12-27

- Branch `feature/dictionary-wkwebview`: Settings Dictionary rows show the shared panel favicon left of each link (`DictionaryLinkIconView` + `FaviconService` cache/fallbacks).
## 2026-12-15

- fastText evidence ported to Mac on branch `feature/autoswitch-candidate-set` (pure Swift lid.176 inference, capped evidence + Vietnamese syllable gate, model downloaded on demand, Settings TTS/Speech model row, `reading.log` fastText on/off) after Tests #492 live log showed the same short-word misses Windows #426 fixed. Waiting for CI + Manh live test before merge.

## 2026-12-12

- Sequence-scored auto-switch ported to Mac on branch `feature/autoswitch-candidate-set` (Windows-proven evidence scorer + Viterbi path, detector top hypotheses, `reading.log` margin/per-word evidence); Tests #489 hybrid build kept as comparison checkpoint. Waiting for CI + Manh live test before merge.
- Hybrid auto-switch candidate set on branch `feature/autoswitch-candidate-set`: installed-voice candidate builder, segmenter switching gate, Reader + on-page wiring, tests, and research notes. Waiting for final CI + Manh live test before merge.
- Diagnostics: added one combined `reading.log` timeline for highlight (sentence/cluster/block structure, word callbacks, transitions, frames, scroll hide/show) and auto-switch (session id, fallback, core/extra candidates, chosen voice segments with rates), with a Diagnose menu Open item; it writes only while diagnostics recording is on and includes the app version/build header.
- Spec: Auto-play source / translation accessibility toggles recorded in `docs/FEATURES/SPEECH_PLAYER.md` §2 (not implemented on Mac yet).


## 2026-12-18

- Branch `feature/rest-window-speed`: two speakers (Read speaker on the Read Lite waiting screen; Reminder speaker + speed presets 150–500 WPM / 0.8x–1.5x in the Focus & Rest card), Try Now on both Focus and Rest eyes rows, `rateOverride` compile fix. Spec: `FEATURES/FAST_READ.md` §10.1. Awaiting Manh's live test before merge.

## 2026-11-23

- 13:51 — Manh chốt: MỞ swipe ngang ở cửa sổ Nghỉ (panel vẫn khoá — không có tab nên không trùng); gộp theo vào phiên tiếp theo (lẻ gộp món 3/3). Ghi doc `FEATURES/FAST_READ.md` §2 + §10 (đợt docs này).
- 13:40 — Release v0.1.12 (stable, Release #36, app = CI353 `f08a9a3f`): Space ở cả 3 đường vào đọc, loa ở cửa sổ Nghỉ (nhớ chung), vuốt dọc đổi font ở cửa sổ Nghỉ, khoá swipe ngang Lite, đổi tên "FastRead Lite Window".
- 13:30 — Manh sửa quy tắc lẻ gộp: món đang chờ gộp THEO vào task tiếp theo nếu cùng nhánh, KHÔNG đợi đợt gộp sau / lệnh gộp tiếp theo.
- 12:26 — Pre-release `v0.1.5.353` (CI353 XANH): đổi tên label nhắc nhở.
- 12:23 — `73e58ba1` (docs-only): theme/style dùng chung + vẽ riêng theo mặt (`FAST_READ.md` §9).
- 12:06 — `e003317f` (docs-only): luồng nhắc nhở chung + mô hình 2 mặt (`FAST_READ.md` §9).
- 11:54 — `f08a9a3f` (CI353): đổi tên "Run reminder in:" → "FastRead Lite Window".
- 10:41 — `daf38565` (CI352 XANH, pre-release `v0.1.5.352`): khoá swipe ngang Lite (panel + cửa sổ Nghỉ).
- 10:28 — PR #11 merged (`ce86e95`): component chung phím/focus read (`ReadKeyboardFocus`).
- 10:20 — `71f242bb` (CI351, bị supersede bởi `daf38565`): loa + trackpad cho cửa sổ Nghỉ.
- 10:19 — (docs-only): 3 quyết định mới về loa read (Manh): (1) thêm loa vào cửa sổ nghỉ; (2) loa nhớ trạng thái chung Full + Lite, lưu bền (thay quyết định 21/11 mỗi mặt giữ riêng); (3) sau này gộp speed audio vào WPM thành 1 control chung. Ghi vào `FEATURES/FAST_READ.md` §10 + `TASK_QUEUE.md`.

## 2026-11-22

- 05:09 — Release v0.1.11 (stable, Release #35, app = CI344 `b0e314f0`).
- Post-release batch (CI347 XANH, pre-release `v0.1.5.347`): `c7ed69ad` book icon spacing, `46c8e357` "Read in:" title, `2cb39c10` nút ngắn + thứ tự nhắc nhở.
- `4bd122c2` (docs-only): quy tắc "sửa lặp → test + log + bắt lỗi + docs" vào `docs/AGENTS.md` §9.
- `ea5745df` (docs-only): block-text UX spec §8.
- `1bee44bf` + `48467629` (docs-only): comma ngắt nhịp — nghiên cứu + doc §6.5 (chưa sửa code).
- 03:05 — `762909cb` (docs-only): `FAST_READ.md` §11 — 3 đường mở read + trạng thái phân mảnh của Space/focus + hướng component chung (làm sau v0.1.11).
- 02:48 — `f50688aa` (CI341, đang chạy): context không cuộn — thêm `.scrollDisabled(true)` ngay trên Text (Window + Lite, trước + sau); gộp cả 2 sửa của `1ca40268`.
- 02:40 — `1ca40268` (CI340, bị supersede bởi `f50688aa`): Style 2 select được text; Lite lấy lại focus khi bắt đầu phát (sửa Space ở reminder/rest-eye read sau Lite).
- 01:53 — Manh chốt: phím trong Read chỉ ăn khi mặt đọc đang focus (không bắt phím toàn cục); doc `FAST_READ.md` §5 + §9 (`6732412d`, docs-only).
- 01:37 — `b77c3102` (CI339 XANH, pre-release `v0.1.5.339`): cỡ icon float mặc định 26→24pt, picker thêm 18/20/22; doc UX spec cập nhật (`a7db2ee3`).
- 00:57 — `b6388f20` (CI338 XANH, pre-release `v0.1.5.338`): sửa Space ở reminder read (`onShowPanel` → `makeKey: true`); icon alternative trong Fast Read (module `Sources/UI/AlternativeIcon/`).
- 23:11 (21/11) — `6bbf32d7` (CI337 XANH, pre-release `v0.1.5.337`): 2 picker cỡ icon float trong Settings → Translation.

## 2026-11-21

- 14:48 — Release v0.1.10 (stable).
- Tesseract OCR fallback MERGED (PR #10, `da885ae8`, CI331 XANH): Tesseract chỉ Apple Silicon, 34 ngôn ngữ, nút tải dữ liệu thiếu.
- Speaker Option B MERGED (PR #9, `474f70b0`): TTS liên tục + word-sync, speaker theo từng mặt, `ProGate`.
- Block-text detection MERGED (PR #8, `9b0816b8`): hover block text → icon float sau debounce 400ms.
- Hover icon + delay batch (`39f1053f` CI334, `593c86b4`, `1e8ff09d` CI336 XANH, pre-release `v0.1.5.336`).
- 30h doc catch-up (`106c757f`, docs-only): Style 2, control-row, click-zoom nit, pin −30°, Focus & Rest trong menubar Reading.
- Blank center-tab bug fixed (`79869410`, CI308): `hasPanelContent` thiếu arm `.translate`.
- Fast Read no-scroll fix (`8c2e6ee5`): `.scrollDisabled(true)` trên context text (bookPage).

## 2026-11-18/19

- Speaker + Style 2 MERGED (PR #4, `32ea3b08`): speaker TTS, speed slider 0.6x–4x, Style 2 "Basic Reading", voice picker dạng overlay.

## 2026-11-16/17

- Đợt redesign panel (`722da9d`, 16/11 22:41): đồng nhất sizing với Windows, flip target generic, gỡ dây nối cursor monitor.
- Text dài không tự dãn — đã sửa (`1fe70a2`, CI #195).
- Docs: cấu trúc docs đầy đủ + cross-link + docs tree; nhánh `m2-m3-tts-ocr` đã xoá (Manh chốt bỏ 17/11), PR #1 đóng không merge; repo chỉ còn `main`.

## 2026-11-11

- Ký CI bằng cert tự ký 'TransPeek Self-Signed 100Years' — đã lên main.
