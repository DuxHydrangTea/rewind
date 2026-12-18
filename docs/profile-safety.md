# Safe profile rollback / Thử bản cũ không đè hồ sơ

**Chạy bình thường:** `./ghost_ledger` vẫn đọc nơi cũ và có thể ghi hồ sơ
đang chơi. F6 ở hub hoặc Pause mở thông tin chỉ đọc; phiên bản hiện ngay,
đường dẫn chỉ hiện khi chọn **Show path**. F6 không chép hay sửa tệp. Nhãn
“mặc định”, “riêng”, “bản sao”, “khôi phục”, “tắt lưu” hoặc “không rõ” nói
về cách khởi chạy, không cam kết các phiên bản hiểu cùng một định dạng.

## Tạo, chơi và kiểm tra hồ sơ riêng

Cần Linux và Python 3.11 trở lên, không cài thêm gói Python. Mọi lệnh sau
chạy trong thư mục dự án hoặc gói Rewind đã giải nén. `--vault` (nếu
dùng) đứng trước tên lệnh, nhận đường dẫn tuyệt đối. Mặc định vault ở
`${XDG_DATA_HOME:-$HOME/.local/share}/rewind-ghost-ledger`. Tên dùng chữ
thường ASCII, số và dấu gạch ngang, tối đa 48 ký tự.

```sh
python3 scripts/rewind_profiles.py create main-lan6
python3 scripts/rewind_profiles.py launch main-lan6 rewind-lan-6
python3 scripts/rewind_profiles.py path main-lan6
python3 scripts/rewind_profiles.py inventory main-lan6
python3 scripts/rewind_profiles.py audit main-lan6
```

- Bản được chọn trong kho mã là `dist/rewind-lan-N`. Gói giải nén chạy đúng
  bản `VERSION` đi kèm `ghost_ledger` và kiểm checksum trước khi chạy.
  Gói chỉ chứa bản của nó; không tự tải hay tìm bản cũ ở máy khác.
- Mỗi hồ sơ dùng `profiles/TÊN/save` riêng, cùng các thư mục XDG và
  thư mục xuất riêng. Lần chạy đầu cố định phiên bản cho hồ sơ đó; lệnh
  từ chối đổi bản ngay trên hồ sơ đã dùng. Hai tên khác nhau có thể chạy
  đồng thời; cùng một tên chỉ được một game hoặc thao tác sao lưu.
- `inventory` chỉ liệt kê tên chuẩn và kích thước. `audit` kiểm tra
  những tệp thuộc các nhóm được nhận diện bằng bản hiện tại, không ghi hồ sơ.
  `VERIFIED` là kiểm tra cụ thể của định dạng; với replay đó là mô phỏng
  lại tới đúng kết quả. `STRUCTURE_ONLY` không xác nhận kết quả hoặc bố cục,
  `UNSUPPORTED_VERSION` không có nghĩa tệp hỏng. Các bản backup được ghi
  nhãn riêng, không tự hồi phục. Có giới hạn số tệp/dung lượng/thời gian.
  Workshop JSON không thuộc phạm vi audit này.

## Giữ nguyên bản gốc rồi thử bản khác

1. Thoát game. Giữ lại bản chạy hiện tại và bản cũ muốn thử.
2. Nếu dùng hồ sơ riêng, tạo snapshot rõ tên. Nếu lưu trực tiếp theo cách
   cũ, chỉ khi đã thoát **mọi** bản chạy trực tiếp, dùng lệnh
   `snapshot-default` thay cho `snapshot`. Công cụ không tự đọc hồ sơ
   mặc định. Với bản chạy trực tiếp nó có thể phát hiện thay đổi trong lúc
   sao chép, nhưng không khóa tiến trình được khởi chạy ngoài công cụ.
3. Xác minh rồi khôi phục thành **tên mới**, không dùng hồ sơ gốc.
4. Chạy đúng bản cũ trên bản sao, kiểm tra tiến độ, phòng và replay cần
   dùng. Nếu bản cũ không hiểu tệp mới, giữ bản gốc; không chép đè bản sao
   trở lại. Đây không phải cam kết hạ phiên bản trên một hồ sơ chung.

```sh
python3 scripts/rewind_profiles.py snapshot main-lan6 before-rollback
# HOẶC: python3 scripts/rewind_profiles.py snapshot-default before-rollback
python3 scripts/rewind_profiles.py verify before-rollback
python3 scripts/rewind_profiles.py restore before-rollback try-lan5 --preview
python3 scripts/rewind_profiles.py restore before-rollback try-lan5
python3 scripts/rewind_profiles.py launch try-lan5 rewind-lan-5
```

Có thể khôi phục riêng các nhóm `settings,stats,archives,replays` vào tên
mới với `restore ... --only settings,stats --preview`, rồi bỏ
`--preview` để ghi. Chế độ này đối chiếu cấu trúc toàn bộ snapshot nhưng
chỉ đọc nội dung và kiểm checksum của nhóm đã chọn. Muốn kiểm tất cả
checksum trước, dùng `verify`.

Snapshot là bản sao dữ liệu `save` cục bộ, không nén, không mã hóa và
không tải lên. Đường dẫn trong manifest chỉ tương đối và UTF-8 hợp lệ.
Giới hạn 4.096 mục, 64 MiB/tệp, 512 MiB tổng và manifest tối đa 2 MiB.
Kiểm tra danh sách, kích thước, SHA-256 và từ chối liên kết, FIFO, thiết bị
hoặc đường dẫn thoát. Các đích mới dùng thao tác công bố không ghi đè của
Linux. Nếu bị kill cứng, thư mục ẩn `.pending-…` có thể còn trên ổ đĩa
nhưng không phải hồ sơ/bản sao hợp lệ; không cần dùng nó để khôi phục. Các
thư mục quản lý phải thuộc bạn và không cho người khác truy cập. Đây không
phải biện pháp cách ly tiến trình khác chạy dưới cùng tài khoản Linux.

## Bàn giao riêng phòng Workshop, không phải toàn hồ sơ

Ctrl+E trong Workshop mở hộp chia sẻ. Mặc định chỉ chia sẻ bố cục và ghi
chú; bật đính kèm replay riêng nếu muốn người nhận kiểm lời giải. Để
chuyển một vài phòng giữa hai thư mục save đang **đóng**, dùng:

```sh
./ghost_ledger --workshop-transfer \
  --from /absolute/source/save --to /absolute/target/save --room phong-mau
# Thêm --commit PLAN_TOKEN mới ghi, nếu preview vẫn còn đúng.
# --include-replay là đồng ý đính kèm replay đã xác minh.
```

Lệnh preview không ghi, lại kiểm dữ liệu khi áp dụng, không ghi đè phòng
có sẵn. Phòng giống bố cục không bị nhập thành bản trùng; khác biệt ghi
chú/tên được báo để bạn giữ tệp nguồn. Có thể dùng `--legacy` để đưa phòng
cũ vào phạm vi hoặc `--from-share` để chọn kho chia sẻ nguồn.
