# UI Design — chỉ mục

> Doc này là chỉ mục UX, trỏ sang các spec chi tiết trong `docs/UI/UX_DESIGN/`.
> Panel UX mac **chưa viết (chưa chốt size)**; các doc còn lại là bản nháp, cập nhật dần.

## Spec UX

| Doc | Nội dung | Trạng thái |
|---|---|---|
| `UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md` | Panel dịch: size, khung layout, snap-back | **CHƯA VIẾT (chưa chốt size)** |
| `UI/UX_DESIGN/FLOAT_ICON_UX_SPEC.md` | Icon float: hình dạng, hover=dịch, click=nghe | Bản nháp |
| `UI/UX_DESIGN/FAST_READ_THEME_STYLE.md` | Fast Read: Theme (màu) vs Style (kiểu đọc), Style 1/2 | Bản nháp |
| `UI/UX_DESIGN/FAST_READ_SELECT_ICON.md` | Fast Read: icon giả khi bôi đen trong Read (loa + hover, không Read) | Bản nháp |
| `UI/UX_DESIGN/HIGHLIGHT_COLORS_UX_SPEC.md` | Highlight: màu + hiện/ẩn 4 lớp (vạch/đoạn/câu/từ, mặc định câu + từ bật) | Bản nháp |
| `UI/UX_DESIGN/APP_UX_OVERVIEW.md` | Tổng quan UX toàn app | Bản nháp |
| `UI/UX_DESIGN/MAIN_NAVIGATION_UX.md` | Menu bar + cấu trúc Settings | Bản nháp |
| `UI/UX_DESIGN/SETTING_UX.md` | UX từng trang Settings | **CHƯA VIẾT** |

## Nguyên tắc UX chung

- **Hover icon → dịch; Click icon → nghe (TTS).**
- Panel tự ẩn khi click ra ngoài; không nút đóng tay.
- Mỗi lần panel hiện là auto-fit nếu cần; kéo tay chỉ to ra trong phiên.
- Trước khi sửa UI: lên khung layout trước, Manh duyệt, rồi sửa theo khung.
  Không đẩy bản mò từng lỗi vặt.
- Native trước, tự chế sau (báo Manh 1 câu trước khi tự chế).

## Liên kết

- [Panel UX (chưa viết)](UI/UX_DESIGN/FLOAT_POPUP_PANEL_UX.md)
- [Icon float UX](UI/UX_DESIGN/FLOAT_ICON_UX_SPEC.md)
- [Fast Read: Theme & Style](UI/UX_DESIGN/FAST_READ_THEME_STYLE.md)
- [Fast Read: icon giả khi bôi đen trong Read](UI/UX_DESIGN/FAST_READ_SELECT_ICON.md)
- [Highlight: màu + hiện/ẩn 4 lớp](UI/UX_DESIGN/HIGHLIGHT_COLORS_UX_SPEC.md)
- [Tổng quan UX](UI/UX_DESIGN/APP_UX_OVERVIEW.md)
- [Điều hướng chính](UI/UX_DESIGN/MAIN_NAVIGATION_UX.md)
- [Settings UX (chưa viết)](UI/UX_DESIGN/SETTING_UX.md)
- [Trạng thái dự án](PROJECT_STATE.md)

## Auto Switch voice placement (Manh 2026-12-24)

Audio tab order keeps System voices above Test. Inside System voices, English voice and Vietnamese voice pickers come first, then the free **Auto Switch voice** toggle (default ON) with its fixed one-voice description, so Test immediately below can verify the chosen behaviour.

## App and menu icons

The menu-bar dropdown shows a leading SF Symbol beside every action, including Quit; labels explicitly use `.labelStyle(.titleAndIcon)` because macOS may otherwise strip menu icons. The diagnostics recording toggle keeps its native checkmark. `Resources/AppIcon.icon` remains the Icon Composer source for Xcode 26, while `Resources/Assets.xcassets/AppIcon.appiconset` is the classic fallback compiled by Xcode 16 on the macOS 15 workflow; `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon` names both.

## Panel footer, popup pin, outside click, pin styles (2027-01-02)
- Footer: GitHub cat icon + **GitHub** centred, version right, URL hidden in click target; link `https://github.com/tranmanhtuanlabs/transpeek-releases`.
- Dictionary popup pin left of Back, independent of panel pin, session-only unpinned on open; X/Esc closes and resets. Gear: **Pin to keep open** (default) / **Pin: Always keep open** (pin filled grey disabled). Gear order Mobile/Desktop, pin rows, Reset window size, Clear cookies and site data. Checkmark rows reserve checkmark column.
- Outside click in dictionary open-mode menu: **Hide popup first** default (click 1 popup, click 2 panel), **Hide popup and panel** old behaviour. Panel pin and popup pin/Always win. One panel handler decides the pair; popup monitor must not race it.
- Pin styles catalogue: Style 1 Gray, Style 2 Blue, Style 3 Orange, Style 4 Mix (unpinned gray, pinned orange); decor row left of gear, tilted +30 degrees, gray/orange sizes intentionally different for now. Main pin right-click style picker, default Style 3 Orange +30 degrees, background follows selected style. Final catalogue straight/tilted rows pending live test.
