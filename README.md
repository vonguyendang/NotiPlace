# NotiPlace

Tiện ích thanh menu (menu bar) giúp tùy chỉnh vị trí hiển thị thông báo trên macOS.

## Tính năng

- Chạy gọn nhẹ trên thanh menu (`LSUIElement`), không chiếm Dock.
- Tùy chọn **9 vị trí** hiển thị thông báo trên màn hình (kèm icon trực quan, mặc định: Top Middle).
- Tùy chỉnh **khoảng cách lề** (`Gọn 10px`, `Mặc định 30px`, `Rộng 56px`).
- Hỗ trợ chuyển đổi nhanh **Tiếng Việt / English** (tự nhận diện theo ngôn ngữ macOS).
- Tự động kiểm tra và cài đặt bản cập nhật mới từ **GitHub Releases** (**Check for Updates…**).
- Hỗ trợ Universal Binary cho cả **Intel (`x86_64`)** và **Apple Silicon (`arm64`)**.

## Yêu cầu hệ thống

- **macOS 15.0 (Sequoia)** trở lên.
- **Quyền Accessibility** (để phát hiện và di chuyển banner thông báo).
- **Xcode Command Line Tools** (`swiftc`, `lipo`, `codesign`) để build từ mã nguồn.

## Cài đặt & Sử dụng

2. Cài đặt vào `/Applications` (tự động build):

   ```bash
   make install
   ```

   Hoặc chỉ build và chạy thử tại chỗ:

   ```bash
   make build && make run
   ```

3. Cấp quyền **Accessibility**:
   - Mở **System Settings → Privacy & Security → Accessibility**
   - Bật quyền cho **NotiPlace**
   - *(Nếu tải `.dmg` từ GitHub Releases và gặp cảnh báo Gatekeeper lần đầu, vào **System Settings → Privacy & Security → Open Anyway** hoặc chạy `xattr -cr /Applications/NotiPlace.app`.)*

4. Nhấn vào biểu tượng NotiPlace trên thanh menu để chọn vị trí hiển thị thông báo mong muốn.

5. *(Tùy chọn)* Chạy unit test hoặc xóa file build tạm:

   ```bash
   make test
   make clean
   ```

## Tác giả & Ghi nhận nguồn gốc

- **Tác giả phát triển (NotiPlace):** **Dang Vo** ([vonguyendang/NotiPlace](https://github.com/vonguyendang/NotiPlace))
- **Ghi nhận nguồn gốc:** Dự án được phát triển và mở rộng từ mã nguồn gốc **PingPlace** của tác giả **Wade Grimridge** ([notwadegrimridge/PingPlace](https://github.com/notwadegrimridge/PingPlace)).
- **Giấy phép:** Phát hành theo **GNU General Public License v3.0** — xem chi tiết tại [LICENSE](LICENSE).
