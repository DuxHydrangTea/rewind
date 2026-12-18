# Rewind – Lần 1

Bản này giữ 5 màn gốc, luật mỗi lần chết luôn tạo bóng và tự lùi
tối đa 0,75 giây, cùng tiến độ đã mở trong hồ sơ người chơi.

| Mục | Thay đổi |
|---:|---|
| 1 | Cài đặt nhập, ngôn ngữ và hỗ trợ tiếp cận được lưu cục bộ. |
| 2 | Đặt lại riêng bàn phím, tay cầm, tiếp cận hoặc ngôn ngữ. |
| 3 | Khi mất focus, tự tạm dừng; thả nút cũ trước khi điều khiển lại. |
| 4 | Phát hiện tay cầm rút/cắm lại và chờ nó về trung tính. |
| 5 | Chỉ dẫn hiển thị nút đang gán hoặc nút tay cầm đang dùng. |
| 6 | Chuyển Anh/Việt cho menu, cài đặt, gợi ý và nguyên nhân chết; hiển thị có dấu. |
| 7 | Checkpoint bị bóng che: tìm rìa trống gần nhất hoặc điểm trước đó, giữ nguyên bóng. |
| 8 | Sau khi tua về giữa không trung, báo điểm đáp dự đoán theo hướng rơi hiện tại. |
| 9 | Báo khi đủ 12 bóng; ưu tiên giữ bóng đang đỡ nhân vật và bóng cơ chế cần thiết. |
| 10 | Trong cùng một tick, nhiều bẫy chỉ trừ một mạng và tạo một bóng. |
| 11 | Mạng cuối phát đường tua rồi Game Over; không hiện đích hồi sinh hoặc âm báo sẵn sàng. |
| 12 | Từ Pause, Enter/T tập tại checkpoint hiện tại; Backspace thoát, giữ nguyên chiến dịch đang dở. |
| 13 | Workshop: undo/redo theo nét vẽ. |
| 14 | Workshop: chọn vùng, copy/paste cả ô trống và dấu mốc. |
| 15 | Workshop: lưu tên, Save As, mở danh sách, nhân bản; giữ tệp cũ. |
| 16 | Báo ô cụ thể gây lỗi khi kiểm hình học phòng tự tạo. |
| 17 | Báo proof đã cũ khi chỉnh nội dung, yêu cầu xác minh lại. |
| 18 | Mẫu phòng công tắc/cửa và phà đã được giải bằng input thật. |
| 19 | Replay xác nhận đúng màn, chế độ và phiên bản trước khi mở. |
| 20 | Replay đi từng tick và xem chậm 1/4 tốc độ. |
| 21 | Replay nhảy tới lần chết hoặc checkpoint trong cùng lượt thật. |
| 22 | Kỷ lục, ghi chú và replay tập tách khỏi hồ sơ chiến dịch. Drill từ Pause không ghi cả hai. |
| 23 | Hồ sơ có bản hợp lệ gần nhất để dùng khi bản chính hỏng. |
| 24 | Giữ bản hỏng riêng khi phục hồi; không ghi đè loại tệp bất thường. |
| 25 | F11 đổi toàn màn hình viền/rời viền, không đổi trạng thái game. |
| 26 | Cùng phép đổi tọa độ từ vùng letterbox cho chuột trong Workshop. |
| 27 | `--benchmark` đo cảnh Last Return đông bóng kèm đồng bộ OpenGL. |
| 28 | Bộ kiểm thử vật lý có hai lần chết liên tiếp, phà và mạng cuối; có script chạy game thật trong Xvfb. |
| 29 | Build từ Git tree sạch; có phiên bản, source tree và manifest SHA-256. |
| 30 | So checksum sau giải nén, chạy lại game được tách khỏi cả cây mã nguồn lẫn các tệp build. |

## Chạy

```sh
cd ~/Projects/rewind
./ghost_ledger
./ghost_ledger --version
```

**Kiểm thử:** `./ghost_ledger --verify`; `./ghost_ledger --smoke` (cửa sổ ẩn);
`./ghost_ledger --benchmark` (cảnh cuối dày, không giới hạn FPS).
Script tùy chọn `python3 scripts/verify_frontend.py --game ./ghost_ledger`
cần Xvfb, libXtst, xwininfo và Pillow có XCB. Nó dùng riêng một màn hình ảo,
âm thanh null và không tải hồ sơ người chơi.

**Kết quả tham khảo:** cảnh cuối 12 bóng đang hiện + 1 bóng mờ; 42 hạt nền
và 32 mảnh vỡ, 50 khung làm nóng rồi 240 khung đo. Trên máy kiểm thử, lượt
đo ẩn có đợi OpenGL hoàn tất cho p50 khoảng **18,07 ms**, p95 **18,47 ms**;
smoke 5 màn thông thường khoảng **59,9 FPS**. Đây là số trên một máy,
không phải cam kết FPS cho mọi cấu hình hoặc mọi cảnh.
