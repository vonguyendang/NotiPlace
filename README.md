# NotiPlace

**Control where macOS notifications appear — lightweight, native, and customizable.**  
**Tùy chỉnh vị trí hiển thị thông báo trên macOS — gọn nhẹ, chạy gốc (native) và linh hoạt.**

---

## About / Giới thiệu

**NotiPlace** is a lightweight macOS menu bar utility (`LSUIElement`) that lets you reposition system notification banners to **9 different positions** on your screen, adjust bottom margins, test notifications instantly, and stay up to date automatically via GitHub Releases.

**NotiPlace** là tiện ích thanh menu gọn nhẹ trên macOS (`LSUIElement`), cho phép bạn đặt banner thông báo tại **9 vị trí** khác nhau trên màn hình, tùy chỉnh khoảng cách lề dưới, gửi thông báo thử nhanh và tự động cập nhật từ GitHub Releases.

---

## Features / Tính năng

- **Menu Bar Native (`LSUIElement`)**: Runs quietly in the menu bar without cluttering the Dock. / Chạy nền trên thanh menu, không chiếm Dock.
- **9 Screen Positions (`⌘1` – `⌘9`)**: Top/Middle/Bottom (Left, Middle, Right) with SF Symbol icons. / 9 vị trí kèm icon trực quan và phím tắt nhanh.
- **Bottom Margin Presets**: Compact (`10px`), Default (`30px`), Wide (`56px`). / Tùy chỉnh khoảng cách lề dưới.
- **Test Notification (`⌘T`)**: Send a sample notification immediately to verify placement. / Gửi thông báo thử ngay lập tức.
- **Bilingual UI (English / Tiếng Việt)**: Auto-detects macOS language with instant menu toggle. / Tự nhận diện ngôn ngữ và chuyển đổi nhanh.
- **Auto-Update**: Silent background check on launch + **Check for Updates…** from GitHub Releases. / Tự động kiểm tra và cài bản mới.
- **Universal Binary**: Native support for both **Intel (`x86_64`)** and **Apple Silicon (`arm64`)**. / Hỗ trợ cả Mac Intel và Apple Silicon.

---

## Requirements / Yêu cầu hệ thống

- **macOS 15.0 (Sequoia)** or later / trở lên.
- **Accessibility Permission** / **Quyền Accessibility** (to detect and reposition notification banners).
- **Xcode Command Line Tools** *(only if building from source / chỉ cần khi build từ mã nguồn)*.

---

## Installation / Cài đặt

### Option 1: Download Release (Recommended / Khuyên dùng)

1. Download **`NotiPlace.dmg`** (or `NotiPlace.app.zip`) from [GitHub Releases](https://github.com/vonguyendang/NotiPlace/releases).
2. Open `NotiPlace.dmg` and drag **NotiPlace.app** into **Applications**.
3. Open **NotiPlace** and grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility**.
   - *Gatekeeper note:* If macOS blocks the first launch, go to **System Settings → Privacy & Security → Open Anyway** (or run `xattr -cr /Applications/NotiPlace.app`).
   - *After updating:* If the Accessibility toggle still appears ON but the app asks again, select **NotiPlace** → click **`(-)`** to remove it, then relaunch and re-enable it.

### Option 2: Build from Source / Build từ mã nguồn

```bash
git clone https://github.com/vonguyendang/NotiPlace.git
cd NotiPlace
make install
```

Other useful commands / Các lệnh khác:
- `make build` — Build `NotiPlace.app` in the project directory.
- `make run` — Launch `NotiPlace.app`.
- `make test` — Run unit tests and Swift typechecks (`x86_64` & `arm64`).
- `make clean` — Remove build artifacts.

---

## Author & Attribution / Tác giả & Ghi nhận nguồn gốc

- **Author / Tác giả (NotiPlace):** **Dang Vo** ([vonguyendang/NotiPlace](https://github.com/vonguyendang/NotiPlace))
- **Original Project / Dự án gốc:** Developed and extended from **PingPlace** by **Wade Grimridge** ([notwadegrimridge/PingPlace](https://github.com/notwadegrimridge/PingPlace)).
- **License / Giấy phép:** **GNU General Public License v3.0** — see [LICENSE](LICENSE).
