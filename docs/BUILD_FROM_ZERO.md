# Build From Zero — TransPeek (mac)

> Hướng dẫn build app từ máy trắng (chưa cài gì), từ lúc clone tới lúc chạy được.
> Chi tiết CI: `GIT-CI-BUILD-SETUP.md`.
> Kiến trúc tổng: `ARCHITECTURE.md`. Quy tắc làm việc: `AGENTS.md`.

## 1. Cần gì (máy Mac)

- **macOS 15.0+** (app yêu cầu macOS 15+, chạy cả Apple Silicon lẫn Intel).
- **Xcode đầy đủ** (cài từ App Store, ~15GB) — **Command Line Tools KHÔNG đủ:**
  CLT không có `xcodebuild` đầy đủ để build project Tuist.
- **Swift 6** (đi kèm Xcode).
- **Tuist** (quản lý project, theo `.tuist-version` + `.mise.toml` trong repo;
  CI cài qua `mise`).
- **Git**.
- Dung lượng trống: Xcode ~15GB + derived data; máy Manh lúc kiểm tra còn ~12GB
  nên ưu tiên **dùng CI build ra app + tải artifact về chạy thử** trước khi cài Xcode local.

## 2. Clone + generate project

```bash
git clone https://github.com/TranManhTuanLabs/TransPeek.git
cd TransPeek
tuist generate
```

- `tuist generate` tạo `TransPeek.xcworkspace` từ `Project.swift` + resolve dependencies
  (Swift Package Manager).
- Mở `TransPeek.xcworkspace` bằng Xcode.

## 3. Build + chạy (Xcode)

- Scheme: **TransPeek**, destination: **My Mac**.
- Build: `Product → Build` (⌘B), chạy: `Product → Run` (⌘R).
- Hoặc bằng lệnh:

```bash
xcodebuild build -workspace TransPeek.xcworkspace -scheme TransPeek \
  -configuration Release -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO
```

- App build ra ở `build/Build/Products/Release/TransPeek.app`.
- Lần đầu chạy: cấp quyền **Accessibility + Screen Recording** (app cần để theo dõi
  selection và chụp màn hình OCR); cấp xong **quit + mở lại app** mới có tác dụng
  (quyền cấp lúc app đang chạy không có tác dụng tới khi mở lại).
- Mở app lần đầu (chưa ký cert thương mại): chuột phải → Open, hoặc `xattr -cr`
  để qua Gatekeeper (app tự ký vẫn bị cảnh báo 'unidentified developer' lần đầu).
- Build mặc định ở trên là **không ký** (`CODE_SIGNING_ALLOWED=NO`) — chỉ để
  chạy thử trên máy mình. Muốn ký bản build local để quyền không bị mất sau
  mỗi lần build mới, xem `APP-SIGN-KEY-PERMISSIONS.md` (ngắn) hoặc
  `SELF-SIGNED-CERTIFICATE-GUIDE.md` (đầy đủ A–Z).
- Muốn phát hành bản build local bằng tay (thay vì qua CI), xem
  `MANUAL-RELEASE.md` §1a — bản build local phải được ký và có số build
  cao hơn bản đã phát hành gần nhất, không thì Sparkle không báo cập nhật.

## 4. Không muốn build? Tải bản có sẵn

- **Trang Releases** của repo: bản pre-release mới nhất `v<version>.<số run>`
  (vd `v0.1.14.421`, file zip đính kèm, tải thẳng từ trang Releases).
  Version lấy từ `MARKETING_VERSION` trong `Project.swift` (hiện 0.1.14);
  số run là số run Tests đã build ra bản đó.
- **Tab Actions → run Tests mới nhất đang xanh → Artifacts**: app artifact
  (chỉ giữ bản mới nhất).
- Check for Updates trong app (Sparkle) chỉ báo khi có bản release thật
  (tag + appcast), không báo pre-release.

## 5. Test

```bash
xcodebuild test -workspace TransPeek.xcworkspace -scheme TransPeek \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
```

- `CODE_SIGNING_ALLOWED=NO` để test không cần ký.
- Test bundle lưu dạng `.xcresult` — nguồn chính xác cho chi tiết từng test.

## 6. CI tự động làm gì

- File `.github/workflows/test.yml` (workflow "Tests"): mỗi lần đẩy code
  lên main/nhánh (hoặc chạy tay) đều chạy test + build app + up artifact
  `TransPeek-macOS-<run>`; run xanh trên main còn tạo **pre-release**
  (tag `v<version>.<run>`, version đọc từ `MARKETING_VERSION` trong
  `Project.swift`, chỉ giữ mới nhất; bản cũ tự xoá). Run mới đẩy lên sẽ
  huỷ run cũ đang chờ (concurrency cancel) — bình thường, không phải lỗi.
- **Mọi lần đẩy code đều build app** — công tắc `[build-app]` trong message
  commit đã bỏ từ lâu, không dùng nữa. Chỉ những lần đẩy không đụng code
  mới không chạy CI: chỉ sửa docs (`docs/**`, `*.md`), chỉ sửa workflow
  (`.github/workflows/**`), hoặc chỉ bump version (`Project.swift`) —
  xem `GIT-CI-BUILD-SETUP.md`.
- `release.yml` (dispatch-only, không gõ version, không push tag): đọc
  version từ `Project.swift`, lấy đúng artifact của lần Tests xanh, kiểm
  tra version/build của app, đóng gói ZIP + DMG + appcast, tạo bản nháp
  để duyệt rồi xuất bản — bản phát hành = đúng bản đã test (hướng B).
  Sau khi tạo release xong, nó tự xoá pre-release nguồn.
- Main khóa qua PR phải xanh mới merge.

## 7. Xử lý lỗi thường gặp

- **Không có `xcodebuild` / build Tuist lỗi:** chỉ cài CLT thì không đủ —
  cài Xcode đầy đủ từ App Store.
- **Quyền Accessibility / Screen Recording không có tác dụng:** quit hẳn app
  rồi mở lại (xem §3).
- **App báo 'unidentified developer':** app tự ký bằng cert tự ký
  'TransPeek Self-Signed 100Years' — cái giá của việc hoãn Apple Developer $99/năm.
  Chuột phải → Open lần đầu để qua.
- **CI đỏ do tải dependency / GitHub API 502:** retry run, đừng sửa code theo.

## Liên kết

- [Setup CI + intervention log](GIT-CI-BUILD-SETUP.md)
- [Kiến trúc](ARCHITECTURE.md)
- [Quy tắc làm việc](AGENTS.md)
- [Trạng thái dự án](PROJECT_STATE.md)
- [Bản đồ docs](STRUCTURE_MAP.md)
- [Ký app local (ngắn)](APP-SIGN-KEY-PERMISSIONS.md)
- [Ký app local (đầy đủ A–Z)](SELF-SIGNED-CERTIFICATE-GUIDE.md)
- [Phát hành tay (kể cả từ bản build local)](MANUAL-RELEASE.md)


## App icon toolchains

Xcode 26 compiles `Resources/AppIcon.icon`; Xcode 16 cannot, so the macOS 15 workflow uses the classic `AppIcon.appiconset` fallback in `Resources/Assets.xcassets`. Keep both in sync when the icon design changes.
