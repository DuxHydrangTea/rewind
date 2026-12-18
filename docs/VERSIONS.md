# Danh mục phiên bản Rewind

Các lệnh dưới đây chỉ đọc tệp phát hành cục bộ, không mở game và không cần mạng.
Chạy từ thư mục dự án hoặc thư mục giải nén của bản có công cụ này:

```sh
python3 scripts/version_notes.py notes
python3 scripts/version_notes.py notes rewind-lan-17
python3 scripts/version_notes.py report rewind-lan-17 --json
python3 scripts/version_notes.py usage --json
```

- **Ghi chú:** tóm tắt những gì thực sự đã phát hành từ LAN1 đến LAN17. Xem các
  mục theo lần trong [changelog](../CHANGELOG.md). Mã Workshop cao nhất không
  có nghĩa mọi phòng sẽ được xuất bằng định dạng đó.
- **Báo cáo:** xem mã bản đã chọn, khả năng đọc bố cục, trạng thái kiểm tra, số
  byte và SHA-256 đo được. Cây nguồn Git chỉ được báo khi cả bản chạy lẫn
  gói khớp dấu kiểm tra đã chốt cho bản phát hành. `manifest-only` nghĩa là
  gói tự khớp với bảng checksum bên trong; không phải chữ ký hay xác nhận
  danh tính người phát hành. Một trường không có đủ bằng chứng là `null`.
- **Dung lượng:** xét tối đa 36 tên cố định: cặp bản chạy và gói Linux x86-64
  của LAN1–18, mỗi tệp tối đa 32 MiB. Chỉ tính tệp thường có đúng một liên kết;
  không duyệt thư mục con, không đi theo liên kết và không tính gói không đánh
  số. Tệp đúng tên vẫn chiếm chỗ dù checksum sai. Tổng là kích thước tệp theo
  byte (`st_size`), không phải số block đĩa hay ước lượng dung lượng có thể dọn.
- **Riêng tư:** không đọc khoản mục hồ sơ, replay cá nhân hay Workshop người
  chơi; không xuất tài khoản, đường dẫn máy, dữ liệu điều khiển hay thời điểm
  sử dụng. Công cụ chỉ in ra màn hình; không tạo, sửa hoặc xóa tệp phát hành.

Chỉ thêm `--json` khi muốn nhận kết quả máy đọc được. Nếu cần lưu bản báo cáo,
bạn tự chọn nơi lưu bằng chuyển hướng đầu ra của shell.
