# AGENTS.md — TransPeek (mac)

> Quy tắc làm việc cho AI (Muse) trong repo này. Đọc trước khi làm việc.
> Bối cảnh tổng: `AI_CONTEXT.md`. Trạng thái hiện tại: `PROJECT_STATE.md`.
> Bản đồ docs: `STRUCTURE_MAP.md`.

> Internal strategy, pricing, Pro gating and competitor analysis for
> this project live in the private Internal-Docs repo under
> `projects/transpeek/`. Read its README index first before strategy or
> competitor work. Never copy that content into this repo, public or
> private; this repo holds only its own technical docs and neutral
> technical conclusions, with no link back.

## Chống regression — rà diff cũ/mới trước khi báo xong/đẩy (Manh 2027-01-02, áp dụng mọi repo)
- Mỗi đợt viết code mới, xoá code cũ hoặc sửa code: trước khi báo xong/đẩy phải diff với bản gốc/main liên quan và rà lại một lượt toàn bộ phần đã xoá, đã sửa, đã viết mới. Mỗi dòng xoá phải trả lời được: xoá vì sao, hành vi cũ nào mất, có chủ ý và Manh đã duyệt chưa; không trả lời được thì khôi phục.
- Lập checklist hành vi cũ quanh khu vực sửa (spec/doc + code cũ) và đối chiếu từng hành vi còn nguyên sau sửa, không chỉ test tính năng mới. Sửa dùng chung/component/event/hook/state phải rà mọi host/nơi dùng.
- Báo cáo đợt sửa nêu diff đã rà, hành vi cũ đã giữ, phần cố ý bỏ/đổi. Chưa rà diff thì chưa gọi là xong, không đẩy.

## 1. Commit và đẩy code

- **Làm local hết tới cuối Phase/milestone lớn rồi mới đẩy lên GitHub MỘT đợt**,
  không đẩy lẻ từng file giữa chừng.
- **Đẩy các file liên quan GỘP 1 COMMIT**, không đẩy từng file qua web editor.
- **Tách bước rủi ro vs gộp sửa độc lập (Manh 2026-11-29 22:18, áp dụng mọi repo):** 2 quy tắc ngược nhau, dùng đúng chỗ — (1) SỬA NHỎ ĐỘC LẬP thì GỘP 1 commit + 1 run CI + 1 lượt test (đỡ tốn CI, quy tắc "lẻ gộp"); (2) VIỆC RỦI RO, BƯỚC SAU DỰA BƯỚC TRƯỚC thì TÁCH từng bước nhỏ, mỗi bước 1 commit riêng — để CI đỏ thì biết đúng bước nào hỏng, revert được đúng bước đó mà giữ phần ngon, không phải mò cả diff hay làm lại từ đầu. Ví dụ: WordPlayer tách 4-5 bước (interface+player → nối timer → nối loa → resume đúng từ → dọn code trùng); còn TokenIndexMap (code mới, không đổi hành vi) thì 1 commit là đủ. Đổi lại là tốn thêm vài lượt CI — đáng giá khi đụng code đang chạy ngon.
- **Đẩy bước riêng liền nhau, chỉ chờ run CI cuối (Manh 2026-12-01, áp dụng mọi repo):** khi việc rủi ro đã tách thành nhiều bước nhỏ (mỗi bước 1 commit riêng, quy tắc trên), thì ĐẨY LIỀN NHAU tất cả các commit đó, KHÔNG đợi CI xanh từng bước rồi mới đẩy bước sau — CI tự hủy run cũ (concurrency cancel, không phải lỗi), chỉ chạy run cuối, nên chỉ chờ 1 run thay vì 3-4 run, đỡ chờ máy hẳn (nhất là lúc máy macOS kẹt). Vẫn cách ly lỗi được: tên test đỏ chỉ đúng bước hỏng (mỗi bước có test riêng), và revert riêng từng bước được. Cái giá: nếu bước đầu lỗi biên dịch thì bước sau không được test — phải sửa rồi đẩy lại 1 vòng. Chỉ dùng cách này khi code đã rà kỹ từng dòng; nếu chưa chắc thì vẫn đợi từng run như cũ. Ví dụ: Lớp 2 auto-switch đẩy liền 3 commit (provider → driver → highlight), run #442/#443 bị hủy, chỉ run #444 chạy.
- **Chọn gộp hay tách commit — tiêu chí rõ (Manh 2026-12-01 20:52, áp dụng mọi repo):** KHÓ / QUAN TRỌNG / DỄ HỎNG code đang chạy tốt thì TÁCH từng bước nhỏ, mỗi bước 1 commit riêng, ĐẨY LIỀN NHAU 1 lượt, chỉ chờ run CI cuối. DỄ / NHANH GỌN / KHÔNG ẢNH HƯỞNG LỚN thì GỘP LUÔN vào 1 commit + 1 run CI + 1 lượt test. (Cách nói gọn của 2 quy tắc trên: "Tách bước rủi ro vs gộp sửa độc lập" 29/11 + "Đẩy bước riêng liền nhau" 01/12.)
- **Commit chỉ sửa docs (`docs/**`, `*.md`) KHÔNG trigger CI** (do `paths-ignore`).
- **Local phải đồng bộ mới nhất theo main trước khi đẩy** — tránh dùng code cũ.
- **Sync main vào nhánh — chỉ trước khi gộp (Manh 2026-12-30, áp dụng mọi repo):** nhánh chỉ sync main trước khi gộp vào main; không sync riêng khi main đổi workflow/hạ tầng để tránh tốn lượt CI, nhất là Mac khan máy. Lần sửa nhánh tiếp theo nếu cần workflow mới thì sync kèm trong cùng đợt sửa đó.
- Sau mỗi lần đẩy, **tự theo dõi run CI mới nhất tới khi kết luận**, rồi báo kết quả.

## 2. Theo dõi CI

- Xem trạng thái xanh/đỏ qua **API GitHub** (poll thưa 5–10 phút/lần, chỉ lúc run đang
  chạy, xong là dừng). **Đọc log CI qua API bị chặn (403) — dùng thẳng trình duyệt.**
- Khi CI bị huỷ do push mới đè lên (concurrency cancel) thì **không cần báo**;
  chỉ báo CI xanh (kèm link tải) hoặc CI đỏ thật.
- **CI đang chờ/chưa chạy thì đừng chờ xong mới đẩy (Manh 23:56):** sửa code xong
  đẩy luôn cho gộp vào run mới nhất — đằng nào cũng mất công chờ, cứ để CI chạy
  là test luôn code mới nhất. Run cũ bị push mới đè lên mà huỷ là bình thường,
  không cần báo.
- **Repo mac hay phải chờ máy — tranh thủ làm luôn (Manh 18/11):** khi CI đang
  chờ máy (queued) mà có yêu cầu mới thì làm ngay, đẩy gộp vào run đang chờ để
  CI chạy một thể rồi Manh test một lượt, đừng để máy chạy xong mới làm rồi lại
  chờ lượt mới. Ví dụ 18/11: trong lúc #230 chờ máy, làm luôn setting "Show
  context around focus word" + sửa nút chìm nền đen, đẩy gộp thành #231.
- **Báo nhanh khi run kết luận**, đừng để Manh phải hỏi "sao build lâu thế".
- Đỏ do tải dependency/GitHub API 502 thì retry, đừng sửa code theo.
- Main khóa qua PR phải xanh mới merge; test nhanh (lint + unit) mỗi push,
  build nặng/đóng gói/UI test chỉ ở main/tag release/chạy tay.

## 3. Sửa UI — khung trước, sửa sau

- **Trước khi sửa UI: lên khung layout trước, Manh duyệt khung, rồi mới sửa dần theo khung.**
  Không đẩy bản mò từng lỗi vặt bắt Manh test từng bản.
- **Bài học từ Windows (chuỗi #150→#159, bug che loa):** nâng min output card
  150→160→170→180→210→218 mà không tìm nguyên nhân gốc — không lần nào hết.
  Đừng lặp lại: **điều tra nguyên nhân trước (cần bằng chứng: ảnh/video đo được),
  rồi mới sửa.**
- Panel UX mac chưa chốt size → chưa có spec chốt; khi chốt thì viết doc đầy đủ
  như bản Windows rồi mới sửa theo doc.
- **Native trước, tự chế sau:** khi cần 1 tính năng/control, **check native
  trước** — native có sẵn và hỗ trợ ngon (đủ dùng, đúng chuẩn hệ thống) thì dùng
  native; chỉ tự chế khi native **không có** hoặc **không hỗ trợ đủ tốt**. Tự chế
  thì **báo Manh 1 câu trước** rồi mới làm. Ví dụ: dropdown tìm kiếm 249 ngôn ngữ
  — SwiftUI có Popover + List + `.searchable` ráp lại được thì dùng native, không
  tự vẽ dropdown từ đầu.

## 4. Tra tên API / enum / mã code / cú pháp

- **Mở thẳng tài liệu chính chủ Apple Developer TRƯỚC khi viết code.**
  Không dùng tên nhớ từ framework khác, không tin trang thứ ba.
- **Tra mã code / cú pháp cũng lấy từ nguồn chính thống trước** — vd Google Cloud
  Translation docs cho mã ngôn ngữ, Apple Developer docs cho SwiftUI/AppKit.
  Không lấy từ kết quả tìm web nhanh hay trang thứ ba (Wikipedia, blog, list tổng
  hợp) làm đáp án — chỉ dùng để tham khảo hoặc cross-check sau khi đã có nguồn
  chính thống.

## 5. Chọn phương án triển khai — đọc mã nguồn thật trước

- **Trước khi làm gì, đọc mã nguồn THẬT của dự án rồi mới chọn phương án triển khai
  tốt nhất.** Phương án phải dựa trên code đang chạy trong repo (cách code hiện tại
  viết, control/API nào đang dùng, hành vi thật của nó), không dựa trên trí nhớ
  về "thường thì làm thế này".
- **Không phụ thuộc hoàn toàn vào trí nhớ.** Trí nhớ chỉ là gợi ý. **Tra lại nhanh
  cho chắc** (mở file code, mở tài liệu chính chủ) với mọi thứ sẽ đưa vào code;
  **tra kỹ khi cần** (logic phức tạp, tên API/enum, hành vi quyết định chọn phương án
  nào, thứ đã từng sai).
- **Đây là dạng tổng quát của §4 (tra tên API/mã/cú pháp):** tên API, mã code, cú pháp,
  hành vi control — tất cả đều phải đối chiếu nguồn thật trước khi dùng.
- **"Native trước, tự chế sau" là 1 phần của việc chọn phương án** (xem §3).
- Bài học (Windows CI #189, 19/11): chọn ComboBox editable + `TextChanged` để lọc
  live 249 ngôn ngữ — từ trí nhớ kiểu WPF, không tra WinUI trước. WinUI ComboBox
  KHÔNG có `TextChanged` (chỉ có `TextSubmitted` khi Enter/mất focus), build đỏ.
  Tra mã nguồn/API thật trước thì đã chọn AutoSuggestBox ngay từ đầu — control native
  sinh ra để gõ-tìm.

## 6. Quy tắc chung

- **Ngắn, hiểu rõ thì làm luôn; dài, chưa rõ, việc nhiều thì hỏi lại** (Manh 18/11/2026, áp dụng mọi repo): (1) trình khung cho anh duyệt trước khi làm; (2) xong rồi thì tóm tắt những gì đã làm.
- **Tính năng mới viết riêng module** — xem quyết định kiến trúc
  `ARCHITECTURE.md` §5.1 (Manh 17/11/2026): `FastRead/`, `BreakTimer/`,
  `Shortcuts/` (1 view dùng chung), khung tab mỏng, chỉ nối mỏng vào code
  chung. Không nhét tính năng mới vào file panel dịch.
- **KHÔNG hardcode** — mọi thứ không nên fix cứng trừ khi thật sự cần; phải có tính
  mở rộng hoặc tự nhận diện (vd flip target theo favorite của user, không fix cặp ENG–VIE).
- GitHub App/connector **không sửa được `.github/workflows/*` (403)**, không xoá được
  file, không tạo được release. Workflow sửa từ Mac rồi push, hoặc qua trình duyệt
  khi Manh cho quyền.
- GitHub web: mặc định giả vờ như **chưa đăng nhập**; chỉ khi Manh nói rõ cho quyền
  thì mới đăng nhập web và thao tác.
- **Khi ghi việc nợ phiên, ghi rõ session/chat nào và repo nào** (vd "mac — TransPeek"),
  tránh chat khác áp nhầm sang repo sai.
- Manh viết sai chính tả thì **tự correct cho đúng** khi đưa vào app; để ý cả chữ
  hoa/thường. NGOẠI LỆ: slogan "Translate anywhere, Peek instantly!" — chỉ hoa T và P.
- Manh dùng từ kỹ thuật / tiếng Anh sai thì **báo hoặc sửa cho đúng ngay lúc đó**.
- Quyết định sản phẩm phải hỏi Manh trước, trừ khi anh liệt kê phương án và bảo Muse chọn.
- Mỗi lần cải tiến workflow thì **tự ghi nhớ** (vào `docs/GIT-CI-BUILD-SETUP.md`), đừng để Manh nhắc lại.

## 7. Về Manh

- Manh **không phải dân IT gốc, đang học, làm theo kiểu vibecode**. Giải thích bằng
  tiếng Việt đơn giản, ví dụ từ chính dự án, không dạy dồn dập. Vừa làm vừa dạy dần.
- Trả lời bằng tiếng Việt, ngắn, trực tiếp, cụ thể. Lần đầu nhắc thuật ngữ thì viết đủ,
  giữ nguyên từ kỹ thuật tiếng Anh (hash, certificate, ...), không dịch gượng.

## 8. Doc mới phải được lập chỉ mục + liên kết, không để lẻ loi (Manh 21/11/2026)

- **Mỗi lần tạo doc mới, cập nhật ngay trong cùng đợt:** (1) thêm doc vào
  `docs/STRUCTURE_MAP.md` (bảng + cây docs + mục Liên kết), và vào
  `docs/UI_DESIGN.md` nếu là doc UX; (2) thêm mục liên kết ở cuối doc mới
  trỏ sang các doc liên quan; (3) thêm link ngược từ các doc liên quan
  trỏ về doc mới.
- **Không để doc lẻ loi, mất liên kết.** Trước khi gọi là xong, kiểm tra lại
  mọi link mới đều trỏ tới file có thật trong repo.

## 9. Sửa lặp nhiều lần không ra thì làm bộ test + log + bắt lỗi + docs (Manh 22/11/2026)

- Bài học (bug che loa panel TransPeek-Windows #149→#164, 17–22/11): mò số
  (nâng min card 150→218, 6 vòng) + đoán nguyên nhân bằng trí nhớ không sửa
  được bug — mỗi lần đoán sai tốn 1 run CI + 1 lượt test của Manh. Chỉ khi có
  log số thật (outer/client/min/baseline) mới biết đúng chỗ thiếu.
- Quy tắc: một bug mà sửa 2–3 lần vẫn không ra thì DỪNG đoán — làm luôn:
  (1) bộ test (test hồi quy cho logic trong Core; logic chỉ có ở UI thì
  checklist test tay rõ ràng); (2) bộ ghi log (log số thật/trạng thái thật
  tại chỗ lỗi, ghi vào file log có đường mở từ tray/menu, không log bằng trí
  nhớ); (3) sự kiện bắt lỗi (log + toast/crash log khi lỗi xảy ra, để lần sau
  có bằng chứng ngay); (4) ghi bài học vào `TROUBLESHOOTING.md` (triệu
  chứng, nguyên nhân gốc, cách sửa, giả thuyết đã bác) — KHÔNG ghi quá
  trình điều tra vào `CHANGELOG.md` hay `TASK_QUEUE.md` (Manh
  12/12/2026). Doc tính năng chỉ sửa khi hành vi/spec thật thay đổi.
- **Vai trò từng doc, không file nào làm bãi chứa (Manh 12/12/2026):**
  `DECISIONS.md` ghi quyết định đã chốt + lý do (riêng, không nhét vào
  `ARCHITECTURE.md` — file đó chỉ mô tả hệ thống hiện tại);
  `CHANGELOG.md` chỉ ghi cái gì đã thay đổi, mỗi mục 1–2 dòng;
  `TASK_QUEUE.md` chỉ chứa việc đang mở / chờ Manh / nợ làm sau, việc
  đóng rồi thì xoá khỏi queue; feedback test và log crash thô KHÔNG
  ghi vào doc, xử lý xong là xong, chỉ bài học bug khó mới vào
  `TROUBLESHOOTING.md`. Bug thường sửa 1 lần xong: commit message +
  1 dòng CHANGELOG là đủ.
- Áp dụng mọi repo (Manh 22/11/2026): rule này có trong AGENTS.md của
  TransPeek (mac), TransPeek-Windows, SeekZip + AGENTS.md chung của Muse —
  agent mới vào repo nào cũng đọc được ngay, không học lại từ đầu.

## 10. Doc trạng thái cập nhật cùng đợt với việc — không để cũ (Manh 09/12/2026)

- **Bài học:** quy tắc 17/11 "docs cập nhật theo sát dự án" chỉ được áp cho doc
  tính năng + workflow — còn doc trạng thái (`TASK_QUEUE.md`, `MASTER_PLAN.md`,
  `PROJECT_STATE.md`, `AI_CONTEXT.md`, `CHANGELOG.md`) không ai đụng, nên sau
  21/11 chúng cũ dần trong khi dự án chạy tới v0.1.17 (TASK_QUEUE + MASTER_PLAN
  vẫn ghi v0.1.10/CI341; AI_CONTEXT vẫn ghi v0.1.3, M2 chưa làm, còn cổng
  `[build-app]`). Không CI nào kiểm tra doc nên cũ là cũ lặng — phải cập nhật
  bằng tay, cùng đợt với việc.
- **Quy tắc:** sau mỗi lần release (đổi version), xong 1 milestone, hoặc gộp 1 PR
  lên main, cập nhật NGAY trong cùng đợt: `TASK_QUEUE.md` (xoá việc đã xong khỏi
  queue, sửa ĐANG LÀM — Manh 12/12/2026: queue không làm kho lưu trữ việc đã đóng),
  `MASTER_PLAN.md` (version + lộ trình), `PROJECT_STATE.md`
  (ảnh chụp nhanh), `AI_CONTEXT.md` (dòng version), `CHANGELOG.md`
  (1–2 dòng thay đổi). Quyết định mới chốt thì ghi vào `DECISIONS.md`
  cùng đợt. "Xong việc" = code + doc trạng thái đều xong; chưa cập nhật
  doc trạng thái thì chưa gọi là xong.
- **Khi Manh hỏi về trạng thái** ("có cái này không?", "làm tới đâu rồi?", "cái này
  xong chưa?"): ĐỌC doc trạng thái trong repo TRƯỚC (`TASK_QUEUE` / `MASTER_PLAN` /
  `PROJECT_STATE` / `CHANGELOG`), rồi mới trả lời theo những gì doc ghi. Nếu doc
  và trí nhớ lệch nhau thì NÓI RÕ là lệch + sửa doc ngay — không trả lời từ trí
  nhớ rồi để doc cũ tiếp.

## 11. App nhúng/tích hợp engine, model, TTS... — phải có hướng hiển thị version + check bản mới (Manh 16/12/2026, áp dụng mọi repo)

- **App nào nhúng hay tích hợp thành phần bên ngoài (engine như 7zz, mô
  hình AI, TTS cloud/local, OCR data, dữ liệu tải về...) thì ngay trong
  lúc làm repo đó, AI và Manh phải cùng bàn hướng xử lý version của
  thành phần đó**, gồm: (1) hiện version hiện tại đang dùng trong
  Settings/About; (2) nút check version mới (đọc số version từ nguồn
  chính thức, chỉ hiển thị + mô tả "bản mới sẽ đi kèm bản cập nhật
  app"); và/hoặc (3) nút link thẳng tới web/release chính thức để user
  tự check thủ công.
- **Tránh nút download thẳng thành phần đó trong app — nguy cơ bị store
  từ chối:** App Store cấm tải executable code (guideline 2.5.2 + DPLA;
  binary như 7zz là Mach-O nên bản Mac App Store không bao giờ tải
  engine về được, sandbox còn cần engine nằm trong bundle ký
  app-sandbox + inherit); Microsoft Store / Play Store cũng hạn chế tải
  code chạy được ngoài kênh store. Bản GitHub tải-về-chạy được về kỹ
  thuật nhưng chuỗi tin cậy gãy: ghim SHA trong app thì nút download vô
  nghĩa (engine mới vẫn cần bản app mới), lấy SHA/manifest từ server
  thành lỗ hổng thực thi code, app tự ký lại binary vừa tải là mẫu hành
  vi malware. **Hướng chuẩn: thành phần ghim version kèm SHA-256 trong
  script đóng gói, cập nhật đi kèm bản phát hành app; trong app chỉ
  hiện version + nút check + link web chính thức.** Trước khi đề xuất
  bất kỳ nút download nào, phải nêu rõ khả năng bị từng store từ chối
  cho Manh quyết.
- Ví dụ đã làm: SeekZip Settings → Engines (16/12/2026) — hiện version
  7zz đang đóng gói (dò từ chính binary), nút "Check for new engine
  version" so với release mới nhất của ip7z/7zip, nút "View 7-Zip
  releases" mở web chính thức; engine 26.05 → 26.06 (vá
  CVE-2026-149744) đi kèm bản SeekZip, không tải trong app.
- Áp dụng cho repo này khi làm mới/sửa thành phần nhúng (TTS
  voice/model, fastText model, OCR data): nhắc Manh bàn hướng version
  theo rule này, không tự triển khai UI check version khi Manh chưa bảo.

## New features — research first, then build the best approach (Manh 2026-12-12, all repos)

For every feature, small, medium, or large (the agent judges the size):
do not invent an approach from memory. Check the internet first, or do
proper research (write a doc comparing options when needed), then pick
the best approach and build that. Inventing first means many test/fix
rounds, then researching and rebuilding anyway — double the work.

- Small, clear feature with a native control/API: a quick check of the
  official reference is enough.
- Medium/large feature, or a problem with several known approaches:
  research properly and record the comparison in docs before coding.
- Lesson: auto-switch for short alternating words — hand-invented
  per-word rules missed lone English words through many test rounds;
  research found sequence labelling (Viterbi scoring), which worked
  immediately and was proven better by live logs.

## Không danh sách thêm tay chắp vá — automatic, research trước (Manh 2026-12-15, áp dụng mọi repo)
- **Không tự duy trì danh sách từ/mục thêm tay vô hạn** (thêm từng ngoại lệ đọc sai vào list): thủ công, phân mảnh, không bao giờ hết, chỉ đúng cho trường hợp đã thêm. Bài học: danh sách từ English thêm tay quality/gratitude/... ở TransPeek-Windows, Manh bác, thay bằng fastText character n-gram + cổng âm tiết.
- **Ưu tiên automatic**: mô hình/thuật toán tự nhận diện, dữ liệu tự sinh từ nguồn chuẩn, component chung dùng lại — đúng hướng code linh động, linh hoạt, flexible, component chung đã dặn từ đầu.
- **Research internet trước, chọn cách đúng hướng rồi mới làm**: gặp bài toán có cách chuẩn của ngành thì dùng cách chuẩn, không tự chế luật chắp vá rồi sửa nhiều vòng.

## License — keep the upstream AGPL (Manh, 2026-12-16)

TransPeek is a fork of MoePeek under AGPL-3.0. **Do not remove the
LICENSE file or the license section in the README, and do not claim
all rights reserved over the derived code** — the upstream license
cannot be revoked by deleting files. Manh's own added code is his
copyright and Pro is written into main; anyone who receives the app
and asks for source receives the whole source. Other repositories
(Windows, SeeLess, SeekZip) deliberately carry no license; this one
is the exception because of the upstream fork.


## Living Documentation & Change Governance (Manh approved 2026-12-16)

Adopted from ChatGPT's review of the LOCKED-label removal in SeeLess;
applies across all of Manh's repos.

### 1. Documentation is living
- Documentation evolves with the actual project; `LOCKED` must not be
  used to prevent documentation updates.
- Documentation that no longer reflects approved product decisions or
  verified implementation is a project defect.
- Update relevant documentation in the same change cycle as
  implementation or approved product decisions.

### 2. Documentation update authority
AI agents may update documentation without additional approval when:
correcting docs to match verified source behaviour; recording an
already approved product/architecture decision; updating implementation
details, verification status, build references, change history;
correcting inconsistencies between canonical documents.
**Do not silently change approved product decisions to match an
implementation that may be incorrect** — doc-vs-source drift is a bug,
but source-vs-approved-decision drift is also a bug. Source does not
become product truth merely because it runs.

### 3. Product decision authority
Manh's approval is required before changing: approved product behaviour
or UX; navigation/menu ordering; established module boundaries; shared
contracts and public interfaces; core architecture and previously
approved architectural decisions. When implementation conflicts with an
approved decision, report the conflict and ask for direction instead of
silently changing either side.

### 4. Verification metadata
Each living specification distinguishes: Document Status (Living Spec /
Historical), Last Reviewed date, Source Verification (Verified / Not yet
verified), and the exact verified build/version when applicable. Never
claim source verification without actually reviewing the relevant
implementation. Editing metadata alone is not a content review — the
Last Reviewed date must reflect a real content review.

### 5. Multi-agent collaboration
Agents respect assigned file/module ownership; shared contracts and
cross-module changes require review; avoid overwriting concurrent work;
use isolated branches and integration checks where available. Tests and
CI protect implementation behaviour; they do not authorize unapproved
product decisions.

### 6. Change completion
A change is not complete until relevant implementation, tests,
documentation and project status records are aligned.
