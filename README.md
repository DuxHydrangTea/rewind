# REWIND · Ghost Ledger

Platformer giải đố 2D viết bằng Odin và Raylib. Bạn có thể chạm đích sau khi
thất bại, bởi mỗi lần ngã để lại **một bậc thang có thật**.

## Chơi ngay

Trên máy Linux x86-64 có giao diện đồ họa:

```sh
cd ~/Projects/rewind
./ghost_ledger
```

Bản nhị phân trong gói nén cũng chạy bằng `./ghost_ledger` sau khi giải nén.
Game dùng cửa sổ 1280×720, X11/XWayland và OpenGL. Không tải bất kỳ tệp âm
thanh, hình ảnh, phông chữ, shader hay dữ liệu màn chơi nào. Âm thanh tạo
bằng mã; nếu thiết bị không sẵn sàng, game vẫn chạy. Không cần Internet.

| Phím | Tác dụng |
|---|---|
| Enter | Mở mục đang chọn trong hub; từ thắng/thua chạy lại; thoát demo để tự chơi |
| A/D hoặc ←/→ | Đi sang trái/phải |
| Space hoặc W | Nhảy; giữ để nhảy cao, thả sớm để nhảy thấp |
| Shift + đi | Tì nhẹ vào một bóng khi đang đứng trên nền |
| Khi chết (không cần phím) | Mất 1 mạng, tạo bóng rắn tại chỗ chết và lập tức lùi theo đường cũ. |
| Enter hoặc Space (khi đang chiếu hiệu ứng/replay) | Bỏ qua hiệu ứng |
| E | Bật công tắc; trên phà đặc biệt ở màn 3, để bóng có thể đi cùng phà |
| Tab | Danh sách màn tập; F3 hoặc chọn ô vàng để vào ba bài kỹ năng luôn mở |
| F8 / F9 / F10 (khi tập) | Tốc độ ½× / đánh dấu chỗ đứng an toàn / quay lại đúng điểm và pha đã đánh dấu |
| C (khi đang tập) | Về checkpoint ngay và giữ các bóng đã đặt trong luyện tập thường |
| F12 | Mở bộ chọn bảy phòng Ga Gió từ hub hoặc khi đang ở Ga Gió |
| Ctrl+F5 | Mở bảy phòng Trạm Thủy Triều; F5 không Ctrl vẫn mở Thử thách |
| Ctrl+Shift+F5 (hub) | Mở năm phòng Xưởng Quán Tính |
| Ctrl+Shift+F4 (hub) | Mở bốn phòng Ga Đổi Bến |
| F8 (bộ chọn Hai người ở Ga Đổi Bến) | Mở/đóng Bàn thử hai vai, không bắt đầu màn |
| Ctrl+Shift+Y (hub / Pause khi chơi thường) | Bật/tắt gợi ý tập đúng chỗ vấp cho phiên hiện tại |
| Ctrl+F3 / Ctrl+Shift+F3 (hub) | Tiếp tục truyện / Mở Sổ Trạm của Linh |
| Ctrl+F7 | Mở Đài Nhịp; F7 không Ctrl giữ tác dụng cũ theo ngữ cảnh |
| Ctrl+F4 | Mở chùm năm phòng Xưởng Thử Máy; F4 không Ctrl vẫn mở Annex |
| J / F5 | Sổ Hành trình / bảng thử thách tự chọn |
| F6 (hub / Pause) | Phiên bản, hồ sơ đang dùng và hướng dẫn thử bản cũ an toàn |
| M / K (menu) | Chọn Standard, Assist, Hard / tự bỏ qua hiệu ứng |
| G | Bật/tắt bóng kỷ lục cá nhân, không va chạm |
| P | Tạm dừng hoặc tiếp tục; khi tạm dừng, giữ trái/phải để xem quanh màn |
| R | Hỏi trước khi chơi lại màn hiện tại; mặc định Hủy |
| V | Xem bot giải cả 5 màn bằng điều khiển thông thường |
| Esc | Thoát |

**Màn 1:** đi sang phải tới dải gai đỏ, đừng nhảy. Lần chết đầu đã tạo một
bóng và nhân vật tự lùi. Khi điều khiển lại được, chạy tới
gần bóng xanh số 1, nhảy lên đó rồi nhảy thêm một lần sang gờ đá cao. Bước vào
vòng vàng. Bấm V nếu muốn xem mẫu. Cờ chuyển từ trắng sang xanh khi đã lưu
checkpoint; biểu tượng mũ vàng góc phải là mạng còn lại.

## Bàn thử hai vai (Lần 24)

Ở hub, bấm **Ctrl+Shift+F4**, chọn **Hai người** bằng **F7**, rồi bấm
**F8** hoặc chọn **Bàn thử hai vai**. Bàn thử không khởi động màn, không
ghi hồ sơ hay kết quả và không cản bạn vào chơi. **F8** hoặc phím **Quay
lại** đóng bàn, đúng phòng và cách chơi đang chọn.

Giữ phím **Phải** đã gán rồi bấm mới **1** hàng trên; giữ **Trái** rồi
bấm mới **2**; giữ **Phải + Nhảy** rồi bấm mới **3** nếu phòng có ba bến,
hoặc **2** nếu có hai bến. Game chỉ xác nhận các phím quan sát được
trong cùng lượt đọc, theo đúng ưu tiên số nhỏ nhất của game. Không đếm
lệnh ở hai thời điểm khác nhau. Sau khi đổi cửa sổ, nhả hết phím rồi chọn
**Bật lại** trên bàn; bàn không tự bật lại khi lấy lại tiêu điểm.

**Chưa thấy** chỉ nghĩa là game chưa nhận tổ hợp đó trong lần thử này,
không phải kết luận bàn phím lỗi. Nếu trùng phím, quay lại và vào **F1**
để đổi phím người chạy. Bạn luôn có thể chơi lần lượt: điều phà trước,
thả phím, rồi người chạy di chuyển.

Bản Linux: `dist/rewind-lan-24`; gói `dist/rewind-lan-24-linux-x86_64.tar.gz`.

## Sổ Trạm của Linh (Lần 23)

Từ hub, **Ctrl+F3** vào chương đầu tiên chưa hoàn thành của *Năm giây còn
lại*. **Ctrl+Shift+F3** hoặc nút **Sổ Trạm** mở sổ; sổ không tự chạy màn.
Sau khi hoàn tất cả năm chương, Ctrl+F3 cũng mở sổ. Kết thúc truyện không đổi.

Chương chỉ được ghi khi bạn **tự qua cổng** và đọc xong hoặc chủ động bỏ qua
đoạn thoại cuối chương. Tắt game giữa đoạn đó chưa tính là qua. Lần mở lại
bắt đầu ở điểm xuất phát của chương kế tiếp, không phục hồi vị trí, bóng,
đồng hồ hay phím từng bấm. Không sửa Chiến dịch, kỷ lục hoặc replay.

Trong sổ, phím **Tương tác** (mặc định **E**) bắt đầu/tiếp tục truyện;
**Xác nhận** (**Enter**) đọc đoạn đã mở; **Luyện tập** (**Tab**) chơi lại
chương đã qua nhưng không ghi thêm; **Quay lại** (**Backspace**) đóng trang
rồi về hub. Các nút theo phím bạn đã gán. Tên và lời thoại chương chưa qua
được giấu; đoạn phụ chỉ hiện nếu đã thật sự mở trong lượt qua chương.
Bạn vẫn có thể đọc lại đoạn đã mở mà từng chọn bỏ qua.

Tiến độ ở riêng trong `story-boundaries/` của hồ sơ đang chọn. Hồ sơ
không lưu vẫn chơi được nhưng không giữ chương cho lần mở sau. Tệp lỗi
giữ nguyên; chỉ các chương trước đó đã được xác nhận xuất hiện trong sổ.

Bản Linux: `dist/rewind-lan-23`; gói `dist/rewind-lan-23-linux-x86_64.tar.gz`.

## Tập lại đúng chỗ vấp (Lần 22)

Mặc định **tắt**. Ở hub hoặc khi tạm dừng một màn chơi được hỗ trợ, bấm
**Ctrl+Shift+Y** để bật/tắt cho phiên hiện tại. Khi cùng một hiện tượng đã
được xác nhận hai lần trong cùng phòng và chế độ, thẻ nhắc chỉ xuất hiện
sau khi chiếu tua xong. Thẻ không dừng trò chơi hoặc tự đưa bạn sang bài tập.

Gợi ý dựa vào việc rời mặt đỡ mà không có cú nhảy thực sự, mặt phà đã
rời chỗ cũ và game phải chọn điểm hồi khác, đà đo được trên sàn trơn khi
không lái ngang, hoặc lần chạm tia đang bật thực sự gây chết. Sơ đồ minh họa
không phải địa hình. Không đủ bằng chứng thì không chẩn đoán.

Nếu thẻ có nút **Tập**, bấm phím Luyện tập đã gán (mặc định **Tab**)
hoặc bấm nút để vào một bài tập có sẵn. Phím Quay lại (mặc định
**Backspace**) đóng thẻ hoặc đưa bạn về đúng lượt đang chơi. Nếu không có
bài phù hợp, thẻ chỉ có lời gợi ý. Bài tập không ghi tiến độ, kỷ lục hay
replay; trạng thái lượt chính được giữ nguyên. Hệ thống không lưu phím
bấm hay gợi ý vào hồ sơ và không quan sát lúc xem replay, tạm dừng hay tập.

```sh
./ghost_ledger --verify-trip
```

Bản Linux: `dist/rewind-lan-22`; gói `dist/rewind-lan-22-linux-x86_64.tar.gz`.

## Ga Đổi Bến (Lần 21)

Ở hub, bấm **Ctrl+Shift+F4** hoặc chọn **Ga Đổi Bến**. **Ctrl+F4**
vẫn mở Xưởng Thử Máy. Bộ chọn mặc định **Một người**; nhấn **F7**
hoặc bấm thẻ để đổi **Hai người**, cùng máy và cùng bàn phím.

- **Một người:** đi và nhảy như trước. Đứng trên lối gọi có đánh dấu, bấm
  **E** (hoặc phím Tương tác đã gán) để gọi đúng bến. Đứng giữa phà đã
  dừng, bấm lại để đi bến kế. Không có người chơi do máy điều khiển.
- **Hai người:** người chạy giữ phím đã gán; người điều độ bấm hàng số
  **1 / 2 / 3** (không phải bàn phím số) để chọn bến hiện có. Phà có thể
  đổi đích khi chạy và giữ ở bến đến khi nhận lệnh khác. Nếu một phím số
  trùng phím người chạy, vào **F1** đổi phím hoặc chọn Một người.

Ở phòng đầu, cổng chỉ mở khi người chạy đi trên phà từ A đến B;
chuyến phà trống hay bóng rắn không mở cổng. Chết vẫn mất một mạng,
tạo một bóng rắn và tự tua đường người chạy.
Phà đứng yên trong lúc chiếu tua, rồi tiếp tục từ đúng vị trí và đích
cũ. Tiến độ của hai cách chơi lưu riêng; qua cổng thật mới mở phòng
kế, không đòi thời gian. **Tab** tập phòng đã mở, không ghi hoàn thành;
**F6** ở kết quả lượt thường xuất replay cả hai luồng điều khiển
(chế độ Một người không có lệnh điều độ riêng).

```sh
./ghost_ledger --verify-ferry
./ghost_ledger --verify-replay /duong/dan/ga-doi-ben.rewind
```

Bản Linux: `dist/rewind-lan-21`; gói `dist/rewind-lan-21-linux-x86_64.tar.gz`.

## Xưởng Quán Tính (Lần 20)

Ở hub, bấm **Ctrl+Shift+F5** hoặc chọn **Xưởng Quán Tính**. Sàn trơn còn
đà khi buông phím; bấm ngược chiều sẽ hãm rồi mới đổi hướng. Dải nhám
hãm nhanh hơn. Đà lúc bật khỏi hai loại sàn này theo nhân vật lên không;
sàn thường và mặt bóng rắn vẫn bám như trước. Nếu điểm tua đúng còn an
toàn, nhân vật trở lại với vận tốc đã ghi ở đó. Khi cần dời đến một
điểm hồi an toàn khác, nhân vật không mang đà cũ theo.

Qua cổng để mở phòng tiếp theo; không cần đạt mốc thời gian, số mạng hay
điểm. Danh sách cho chọn lại phòng đã mở. **Tab** tập riêng, không ghi hoàn
thành; **P → R** thử lại phòng, **Backspace** từ Pause về bộ chọn. Tiến độ
Xưởng lưu riêng theo bố cục bên trong hồ sơ hiện tại, không đổi hồ sơ
Chiến dịch, truyện hay kỷ lục. Với chế độ không lưu, phòng đã mở giữ đến
khi rời chương. **F6** chỉ xuất replay khi bạn chọn bấm sau một lượt
thường đã về đích; replay xem lại đúng bố cục và loại sàn.

```sh
./ghost_ledger --verify-momentum
./ghost_ledger --verify-replay /duong/dan/luot-xuong-quan-tinh.rewind
```

Bản Linux: `dist/rewind-lan-20`; gói `dist/rewind-lan-20-linux-x86_64.tar.gz`.

## Năm giây còn lại (Lần 19)

Ở hub, bấm **Ctrl+F3** hoặc chọn thẻ **Năm giây còn lại**. Linh trở lại trạm
sau đêm phong tỏa để tìm Kha. Mai nghe được qua liên lạc nội bộ; ở từng khu,
đến sát điểm có dấu thoại và bấm **E** (phím tương tác đã gán). Bạn vẫn cần
qua các cổng bằng chính đường chơi: bóng rắn đỡ chân, phà và thiết bị
không tua theo người. Chuyện của ba người đi tới một kết thúc, không có
nhánh lựa chọn đáp án.

**Enter** hoặc một lần bấm **E** mới đọc câu tiếp. **Space** bỏ đoạn thoại
hiện tại; nút trên màn hình cũng dùng được. Thế giới đứng yên khi đọc và
lượt chết không lặp đoạn đã đọc. Sau khi nói chuyện với Kha ở cổng cuối,
hãy bấm **E** mới ở chốt cửa rồi tự đi qua cổng ra. Tuỳ chọn Tiếng Việt /
English ở F1 vẫn áp dụng. Có thể thử lại phòng hiện tại từ Pause mà không
sửa lượt Chiến dịch/PB. Bản 19 chỉ giữ tiến độ trong phiên; từ bản 23
Sổ Trạm ghi nhận ranh giới chương, không lưu giữa màn. **P → R** thử lại
phòng hiện tại theo phím mặc định.
`Ctrl+F3` không thay cách dùng F3 thường ở các chế độ cũ.

Bản Linux: `dist/rewind-lan-19`, gói `dist/rewind-lan-19-linux-x86_64.tar.gz`.

## Tủ bản chơi (Lần 18)

Chạy `python3 scripts/rewind_versions.py list` để xem bản đánh số trong
`dist`, theo thứ tự số. Lệnh chỉ đọc, không chạy bản nào, không chạm hồ
sơ. `verified` là khớp dấu kiểm tra đã chốt cục bộ; `consistent` chỉ là
tự khớp checksum, không phải chữ ký. Khi chạy từ gói đã giải nén, danh
mục kiểm bản chạy và hai dấu phiên bản/cây nguồn. Dùng
`sha256sum -c SHA256SUMS` từ thư mục đó để đối chiếu mọi tệp trong gói.

Để dùng thử một bản đã ghim trong hồ sơ mới, hãy chọn tên chưa tồn tại:

```sh
python3 scripts/rewind_versions.py preview rewind-lan-17 --profile thu-lan-17 --new
python3 scripts/rewind_versions.py launch rewind-lan-17 --profile thu-lan-17 --new --confirm TOKEN
```

Thay `TOKEN` bằng `plan_token` của lần xem trước, giữ nguyên bản và hồ
sơ. Chỉ lệnh thứ hai tạo hồ sơ riêng và mở game, không đổi `./ghost_ledger`
hay di chuyển dữ liệu. Với hồ sơ đã tạo, bỏ `--new` ở cả hai lệnh; không
dùng lại hồ sơ đã khóa vào bản khác. Bản chưa ghim (gồm chính LAN18 khi
đứng riêng) cần thêm `--expect-binary SHA256` từ nguồn đối chiếu bạn đã
tin cậy vào cả hai lệnh, không lấy mã đo được của tệp lạ làm bằng chứng.

Muốn xem tủ trong game, tạo bản chụp đọc-only theo ý bạn rồi mở **F6 →
Tủ bản chơi** từ hub hoặc khi tạm dừng:

```sh
python3 scripts/rewind_versions.py list --ui > /duong/dan/rewind-versions.tsv
REWIND_VERSION_CATALOGUE=/duong/dan/rewind-versions.tsv ./ghost_ledger
```

Nếu không cung cấp bản chụp, tủ chỉ báo chưa có dữ liệu. Nó không quét
máy hay tự mở game/bản khác; nút sao chép chỉ chép lệnh xem trước.
Xem [ghi chú, báo cáo và dung lượng](docs/VERSIONS.md). Với một tệp do bạn
chọn, dùng `python3 scripts/workshop_versions.py --help` hoặc
`python3 scripts/rewind_replay_verify.py --help` để kiểm tra trên bản tương
thích; các lệnh kiểm không ghi tiến độ.

Bản Linux: `dist/rewind-lan-18`, gói `dist/rewind-lan-18-linux-x86_64.tar.gz`.

## Vệt & Máy (bảy phòng phối hợp)

Bấm **Ctrl+Shift+F10** ở hub, hoặc chọn thẻ **Vệt & Máy**. **Ctrl+F10**
vẫn mở **Dấu Vọng** cũ. Trong phòng phối hợp, biểu tượng cạnh phím **E**
cho biết chính xác một hành động được nhận. E khi đang bám chỉ buông cáp;
hãy nhả phím rồi bấm lại để phát dấu vọng ở nút sẵn sàng. Dấu vọng không
có va chạm, còn bóng rắn vẫn đứng lên được.

Trong Workshop, **Ctrl+Shift+B** thêm mẫu Dấu Vọng + Cáp, **Ctrl+Shift+N**
thêm mẫu Dấu Vọng + Van, **Ctrl+M** bật/tắt E phối hợp. Trong bộ soạn gói
(**Ctrl+P**), **F5** chọn gói phiên bản 2 cho phòng Dấu Vọng có E phối hợp;
**F6** là lựa chọn đính kèm bằng chứng riêng. Xem trước phạm vi, kênh và cổng
rồi mới xác nhận tên mới. RPK2/RPX2 cần bản 17 trở lên; bản 17 vẫn đọc các
gói cũ và phòng V9 độc lập. Replay gói cần đúng gói/bố cục, không dùng thế
cho replay Dấu Vọng độc lập.

```sh
./ghost_ledger --verify-echo-links
./ghost_ledger --pack /duong/dan/vet-va-may.rpk
./ghost_ledger --verify-pack-replay /duong/dan/luot.rewind --echo-links
```

Bản Linux: `dist/rewind-lan-17`, gói `dist/rewind-lan-17-linux-x86_64.tar.gz`.

## Dấu Vọng (bảy phòng tùy chọn)

Ở hub, bấm **Ctrl+F10** hoặc chọn thẻ **Dấu Vọng**. Chọn phòng bằng chuột,
**Enter** để chơi hoặc **Tab** để luyện không ghi kết quả. Tử nạn trong vùng
có dấu vẫn để lại một bóng rắn, đồng thời ghi tối đa **2 giây** đường đã đi.
Bấm **E** ở nút đúng kênh để phát dấu vọng một lần. Hình nét đứt không có
va chạm: bạn đi xuyên được, không đứng lên được. Chỉ dấu vọng đúng kênh
mở cửa liên kết; tùy phòng, cửa mở theo bộ đếm hoặc khóa ở trạng thái mở.
Các dấu đang phát và bộ đếm đứng yên trong hoạt ảnh tua, sau đó tiếp tục;
chơi lại phòng xóa chúng.

Trong Workshop, **Ctrl+L** mở cọ Dấu Vọng; **J** đổi vùng ghi/nút/cảm
biến/cửa, **, / .** chọn kênh, **[ / ]** đổi thời lượng, **F** đổi cửa
chốt/có giờ. Chỉ phòng có Dấu Vọng dùng V9; bản nháp chưa đủ thiết bị không
được coi là đã kiểm chứng. V9 Dấu Vọng xuất/nhập phòng riêng, không gộp với
luật E phối hợp cũ hoặc Pack.

```sh
./ghost_ledger --verify-trace
./ghost_ledger --verify-replay /duong/dan/dau-vong.rewind
```

Bản Linux: `dist/rewind-lan-16`, gói `dist/rewind-lan-16-linux-x86_64.tar.gz`.

## Chất lượng cảnh (LAN15)

Mở **F1 → Chất lượng cảnh**. So sánh **50% / 75% / 100%** trên cùng
cảnh đang dừng; chọn **Áp dụng** để lưu, hoặc **Hủy** để trở về như cũ.
Giảm tỷ lệ cảnh không giảm độ nét của chữ, không đổi chuột hay va chạm.
Có thể giữ 100% như bản cũ, hoặc chọn **Tự điều chỉnh khi chơi**: tỷ lệ
đang chọn là trần, game chỉ giảm/tăng lại khi nhiều mẫu vẽ đạt điều kiện.
Nếu không đo hoặc cấp phát được, game giữ một lựa chọn cố định an toàn.

Trong replay, **F7** đổi tỷ lệ cảnh của phiên xem mà không thay đổi tệp.
Xem [quy trình kiểm hiệu năng](docs/performance-lan15.md) để tái đo trên máy
của bạn. Bản chạy: `dist/rewind-lan-15`; gói Linux:
`dist/rewind-lan-15-linux-x86_64.tar.gz`.

## Liên Khu (bảy phòng phối hợp)

Ở hub, bấm **Ctrl+F9** hoặc chọn thẻ **Liên Khu**. **Enter** chơi phòng,
**Tab** luyện phòng đã mở mà không ghi tiến độ. Tiến độ Liên Khu tách khỏi
Chiến dịch và Xưởng Thử Máy. Ghi được hình bóng đứng trên băng tải mới có
bậc để qua cửa nhịp ở phòng 3; ở phòng cuối, chọn nhầm nhánh vẫn còn bến cứu hộ.

Trong phòng có `mix:true`, một lần **E** chỉ dùng thiết bị thật đang được
chỉ dẫn. Nếu hai thiết bị cùng trong tầm, ưu tiên tâm gần hơn; hòa chính xác
chọn theo loại cố định, sau đó đến thứ tự thiết bị trong phòng. Lúc đang bám
cáp, E dùng để rời cáp. Rời cáp trong nước giữ nguyên vị trí ở bước rời;
dòng nước bắt đầu tác động ở bước vật lý tiếp theo. Mặc định các phòng
Workshop cũ không bật luật này.

Trong Workshop, **Ctrl+B** mở mẫu Nước + Cáp, **Shift+B** mở mẫu Gió + Cửa
Nhịp. **Ctrl+M** bật/tắt luật phối hợp ở phòng đang chỉnh; thay luật cần
chơi lại để kiểm chứng. V8 cũ vẫn mở bằng bản mới. Bản cũ có thể không đọc
phòng V8 mới có trường `mix`.

```sh
./ghost_ledger --verify-lien-khu
./ghost_ledger --fixture-lien-khu lien-khu.rpk
./ghost_ledger --pack lien-khu.rpk
./ghost_ledger --verify-pack-replay /duong/dan/phong.rewind lien-khu.rpk
```

Kiểm và xem replay không thêm tiến độ. Bản chơi và gói Linux:
`dist/rewind-lan-14`, `dist/rewind-lan-14-linux-x86_64.tar.gz`.

## Đài Nhịp (bảy phòng tùy chọn)

Mở thẻ **Đài Nhịp** hoặc bấm **Ctrl+F7** ở hub. Nhìn thanh pha và biểu
tượng cửa/bục để canh đường đi, kể cả khi tắt âm. E ở công tắc dịch
nửa pha cho **một** nhóm; E trên bàn hãm đặt bóng nếu không cạnh công
tắc. Bóng giữ đúng nhóm đứng lại, những nhóm khác vẫn chạy. Cửa chờ
khi chỗ khép có người hoặc bóng; trong hiệu ứng lùi, thế giới giữ
nguyên pha và chỉ nhân vật lùi lại. Tab ở bộ chọn là luyện tập không
ghi kết quả. Hai lối của **Two Ways Through** khác nhau về thời điểm
và đường đi, không phải chỉ thay tên.

Trong Workshop: **H** cửa, **Y** bục nhịp, **X** bàn hãm;
**, / .** chọn nhóm, **[ / ]** đặt chu kỳ, **mũi tên** chỉnh lệch pha,
**F** đổi nửa chu kỳ đặc. Chỉ phòng có nhịp dùng V7; thay nhịp thì
cần kiểm lại lời giải. Đài Nhịp lưu riêng theo phòng và bố cục.
Kiểm tra riêng bằng `./ghost_ledger --verify-rhythm`.

## Xưởng Thử Máy và chùm phòng Workshop

**Ctrl+F4** ở hub mở năm phòng mẫu. Enter vào phòng hoặc sang phòng tiếp
sau khi chạm cổng; Tab luyện phòng đã mở, không ghi hay mở phòng mới.
R chơi lại một phòng mà không mất các phòng đã qua. **F6** ở kết quả lưu
replay phòng hiện tại. Khi hoàn thành cả chùm, **F7** lưu tóm tắt không kèm
input; **Shift+F7** có thể kèm replay phòng cuối đã kiểm.

Trong Workshop, **Ctrl+P** chọn từ các phòng đã lưu, sắp thứ tự và đặt tên.
**F6** trong hộp soạn là bật riêng đính kèm replay đã được kiểm. Khi
xem danh sách bằng **F7**, preview không ghi; xác nhận mới chép vào tên không
trùng. Chùm xuất ra không mang ghi chú riêng. Mã chùm tính từ nội dung
từng phòng theo thứ tự. Sửa tên bìa hợp lệ không đổi mã; xếp lại phòng
tạo chùm mới. SHA-256 phát hiện nội dung bị đổi; replay phải mô phỏng lại
đúng kết quả. Đây không phải chữ ký của người phát hành.

```sh
./ghost_ledger --pack /duong/dan/chum-phong.rpk
./ghost_ledger --verify-pack /duong/dan/chum-phong.rpk
./ghost_ledger --verify-pack-replay /duong/dan/luot-choi.rewind /duong/dan/chum-phong.rpk
./ghost_ledger --verify-packs
```

## Trạm Thủy Triều (bảy phòng tùy chọn)

Chọn thẻ ở hub hoặc bấm **Ctrl+F5**. Nước nông làm chậm bước. Khi đầu chìm,
bạn có 2,5 giây hoạt động trước khi hết khí; giữ nhảy để nổi, theo mũi tên
dòng chảy và tận dụng túi khí. Bấm nút tương tác cạnh van để đổi mực của bể
tương ứng. Ở bể có dấu nổi, nút này để lại bóng (nếu không đứng cạnh van);
bóng cũng xuất hiện khi hết khí và có thể nổi làm bậc. Sau mỗi lần chết,
nhân vật lùi lần theo hành trình đã đi; mực, van và bóng giữ nguyên.
Phòng **Flood Valve** có điểm lưu khô gần van: mở Pause, chọn tập ngay
điểm lưu mà không thay đổi lượt và kỷ lục đang chơi.

Workshop: **U** kéo vùng nước, **V** đặt van, **, / .** chọn ID bể,
phím mũi tên chọn dòng, **[ / ]** chỉnh mức, **P** đổi độ sâu ban đầu,
**F** đánh dấu nâng bóng. Phòng có nước dùng định dạng V6 và cần xác minh
lại replay nếu đổi vật lý. Trạm dùng hồ sơ riêng ràng buộc với bố cục.
Kiểm tra không mở cửa sổ bằng `./ghost_ledger --verify-water`.

## Hồ sơ riêng và thử bản cũ

Xem [hướng dẫn sao lưu và thử bản cũ](docs/profile-safety.md). Chạy trực tiếp vẫn
dùng hồ sơ trước đây. Nếu muốn thử một bản khác, tạo snapshot và khôi phục
thành tên riêng, không đổi bản trên hồ sơ đang chơi.

## Cài và dựng từ mã nguồn

1. Cài bản Odin cho hệ điều hành đang dùng theo [hướng dẫn chính thức](https://odin-lang.org/docs/install/).
   Nếu giải nén bản dựng sẵn, giữ nguyên cả thư mục `vendor`, thêm thư mục có
   trình biên dịch vào PATH và thử `odin version`.
2. Bản này đã chạy với Odin `dev-2026-11-nightly:9a69916`, dùng binding
   [vendor:raylib](https://pkg.odin-lang.org/vendor/raylib/) 6.2 đi kèm.
   Không cần tải sprite hay cài thêm raylib bằng tay trên máy đã kiểm tra.
   Trên Linux cần linker C, các thư viện phát triển X11/OpenGL tương ứng và
   driver đồ họa của máy. Bản Raylib cũ có thể khác chữ ký DrawCircleGradient.
3. Chạy tại thư mục chứa main.odin:

```sh
odin run .
# Hoặc dựng bản chạy đã kiểm tra rồi chạy:
odin build . -o:none -thread-count:1 -out:ghost_ledger
./ghost_ledger
```

## Cơ chế và cân bằng

- Mạng là ngân sách **mỗi màn**: Standard 5, Assist 7, Hard 3. Qua cổng nạp
  lại đầy; checkpoint không nạp mạng. Lần chết cuối vẫn lùi theo đường cũ
  rồi Game Over, không hồi sinh. Chơi lại từ màn đầu.
- Mỗi lần chạm gai, laser hoặc đáy vực đều tạo bóng rắn tại đúng tọa độ chết,
  trừ 1 mạng và lập tức chiếu nhân vật lùi theo đường đã đi trong 5 giây qua.
  Đoạn lùi tối đa 0,75 giây. Bóng mới và các bóng cũ vẫn ở lại; điểm hồi
  sinh phải đứng được trong thế giới hiện tại. Màn tập không trừ mạng.
- Bóng thông thường không rơi, không trượt. Bóng đặt trên phà được đánh dấu
  ở màn 3 chạy đồng tốc với phà. Chỉ Shift + đi mới dịch bóng được tối đa 12 px
  so với chỗ cũ, không xuyên địa hình hoặc bóng khác. Bóng tồn tại tới khi qua
  màn hay chơi lại. Mảng cố định 12 chỗ: nếu tùy chỉnh số mạng cao hơn, bóng
  cũ nhất mất tính rắn và mờ dần khi hết chỗ. Bục phà không đi qua vùng gai.
- Vật lý tiến theo bước 1/120 giây, vẽ nhắm 60 FPS. Va chạm AABB tách X và Y,
  vận tốc rơi tối đa 860 px/s. Giữ được quyền bật nhảy 0,1 giây sau mép vực
  và đệm phím nhảy sớm trước lúc đáp khoảng 0,1 giây.
- Nhảy tối đa đo được 108,5 px; mỗi gờ khóa cao 134–142 px. Một bóng cao 48 px
  làm độ chênh còn 86–94 px. Rào cản đến từ hình học, không phải khóa đếm chết.

| Màn | Thử thách | Số mạng dùng trong replay |
|---|---|---:|
| First Light | Tạo bậc đầu tiên, nhảy qua khe | 1 |
| The Breach | Qua vực, bật E ở trạm xa để mở cầu tắt, tạo bóng leo gờ | 1 |
| Night Ferry | Canh phà, đặt bóng đè tấm áp lực để mở cổng | 1 |
| Two Debts | Dưới: hai gờ khóa. Trên: bật E, đi phà vượt gờ thứ hai | 2 dưới / 1 trên |
| Last Return | Hai bậc bóng, phà, laser theo nhịp và chuỗi bục hẹp | 2 |

## Kiểm tra lại

```sh
odin check . -vet -warnings-as-errors
odin run . -o:none -thread-count:1 -- --verify
./ghost_ledger --demo
./ghost_ledger --smoke
```

`--verify` chạy không cần mở cửa sổ. Bot chỉ đưa hướng đi và phím nhảy vào
vòng vật lý thật. Có kiểm tra 16 pha phà khởi động khác nhau, nhảy thấp/cao,
đệm phím, mép vực, va sườn phà, nền, tường, trần, đứng trên bóng, đẩy bóng,
giới hạn số bóng, thua và khởi động lại. `--demo` là bản replay có hình.
`--smoke` cần display, vẽ 380 khung hình trong cửa sổ ẩn, tua nhanh 20 bước
vật lý mỗi khung và in FPS trung bình; sai số do GPU, compositor và tải máy.
Ngoài ra kiểm tra pixel của nhân vật thật trên bốn khung tua ngược, kể cả
giữa hai đầu đường; không chụp app hoặc cửa sổ khác.
`--snap` giống smoke nhưng xuất thêm ba ảnh PNG của riêng game vào thư mục
đang chạy. Ảnh không phải tài nguyên của game.

## Bản đồ mã nguồn

Mã nguồn từ LAN13 nằm trong các gói dưới `src/`; Xem [bản đồ mã nguồn](docs/ARCHITECTURE.md)
để tìm đúng chỗ sửa. `main.odin` ở gốc chỉ giữ lối vào `odin run .`.

**Hướng mở rộng:** thêm phòng bằng các hàng `Row` trong level.odin, lưu
replay của người chơi, thêm chế độ tính giờ hoặc bảng thành tích ít bóng nhất.


## Bản mở rộng 1–20

1. **Tua nhân vật, không tua thế giới.** Mọi lần chết đều tự tua.
   Vòng lịch sử ghi trạng thái ở 120 Hz và tìm đúng khung 600 bước trước; nếu
   ngắn, vướng gai, cửa, bóng, laser hoặc mất mặt phà thì chọn khung an toàn
   gần mốc nhất. Đường lùi vẫn phát đủ đến mốc 5 giây hoặc mẫu cũ nhất
   đã ghi, kể cả khi mốc cũ không an toàn. Sau đó mới chuyển rõ ràng tới
   vị trí an toàn hoặc checkpoint. Nếu chưa ghi được đường đi, về cờ ngay
   và báo NO PAST TRACK, không hiện thanh tua. Trạng thái giữ tốc độ dọc và
   hướng nhìn; xác nhận lại bề mặt đang đỡ chân trong thế giới hiện tại.
   **Nhân vật thật lùi ngược theo các vị trí đã ghi**, qua đổi hướng và đỉnh
   cú nhảy, tối đa 0,75 giây cho đoạn lùi. Chuyển cảnh an toàn nếu cần thêm
   tối đa 0,16 giây. Camera theo nhân vật.
   Các khung liên tiếp chỉ đứng yên gộp lại khi chiếu, nhưng không đổi mốc hồi
   sinh. Hình ảnh đi qua đoạn
   cũ không kích va chạm; vật lý chỉ chạy lại khi về khung đích an toàn.
   Nếu phải về cờ, hiện riêng BEACON RETURN. Enter/Space để bỏ hoạt ảnh;
   bật FX ON trong menu (phím K) nếu muốn xem.
2. **Đặt bóng và tua cùng lúc.** Cái chết mất đúng 1 mạng và đặt đúng 1 bóng
   tại chỗ chết. Mọi bóng vẫn còn khi nhân vật lùi. Điểm về được chọn sau khi
   tính bóng mới, để người chơi không xuất hiện chồng lên bóng.
3. **Đường đi và đích tua.** Vừa bắt đầu tua, màn chơi hiện đường cũ, bóng ở
   điểm quay lại và mũi tên tốc độ. Mốc thay thế tô vàng, hiện SAFE POINT
   hoặc BEACON RETURN.
4. **Không phải bấm khi chết.** Không có phím kích hoạt hay màn lựa chọn.
   Enter/Space bỏ qua hiệu ứng đang chạy; K ở menu bỏ qua tự động.
5. **Mạng tính theo màn.** Chỉ qua màn mới nạp lại. Cờ là nơi quay về khi
   không còn khung lịch sử an toàn, không nạp mạng.
6. **Hướng dẫn bằng cảnh.** Màn 1 dùng gai đỏ, cổng vàng, số và viền đỉnh
   bóng, rồi một đường nhảy chấm vàng đến gờ. Không buộc mở trang hướng dẫn.
7. **Hai đường thật ở Two Debts (màn 4).** Cả hai đều cần bóng đầu tiên.
   Đường dưới qua khe và đặt bóng thứ hai. Đường trên: bật E trên gờ đầu,
   nhảy sang phà khi nó áp sát, đi tới nửa phải và nhảy lên gờ thứ hai. Bot
   kiểm thử qua cả hai bằng điều khiển, không đặt bóng sẵn.
8. **Phà độc lập.** Hiệu ứng chỉ tạm ngưng mô phỏng; không
   hoàn nguyên đồng hồ/phà. Khi chơi lại phà tiếp tục từ pha hiện tại. Lần
   tua tiếp theo chỉ dùng phần đường đã đi sau khi vừa quay lại. Nếu
   snapshot đứng trên phà giờ không còn bề mặt đỡ, dùng mốc an toàn khác.
9. **Cầu tắt.** E trên bệ xa của vực màn 2 mở cầu quay lại và cầu không
   đóng khi chết, hồi sinh hoặc tua.
10. **Tập riêng.** Tab chọn màn đã mở. Không giới hạn số lần thử, C về cờ,
    không ghi kỷ lục, không mở khóa hoặc làm mất tiến độ chiến dịch.
11. **Tấm áp lực.** Màn 3: bóng nằm đè tấm ở gần gai làm cổng phía trên mở;
    tấm và bóng đổi dấu báo. Tua giữ nguyên tấm đang đè.
12. **Laser theo nhịp.** Màn 5: bóng chắn chùm theo vị trí thật. Vệt sáng
    dừng ở cạnh bóng gần đầu phát nhất, không gây sát thương phía bị che.
13. **Phà chở bóng.** Phà có dấu ở màn 3: bấm E khi đứng trên phà để hy
    sinh, mất một mạng, đặt bóng và tự tua theo luật thường. Bóng đó đi cùng
    phà; bóng thường đứng yên.
14. **Nhịp vọng.** Bóng ở đĩa 2S màn 5 kích một nhịp ngắt laser và lặp đúng
    một lần sau 2 giây mô phỏng. Chỉ lặp nhịp, không tua lại toàn bộ phím.
15. **Bóng dễ đọc.** Viền trên sáng, cạnh ngắt, mắt/hướng và nhãn số; báo
    bóng giữ tấm áp lực, chở, hoặc đang chờ nhịp.
16. **Huy hiệu tùy chọn.** Thắng với 1 bóng, luôn quay về một khung lịch sử
    an toàn thay vì về cờ (NO BEACON), hoặc thắng cả hai đường màn 4 trong
    cùng chế độ. Huy hiệu không khóa nội dung.
17. **Bóng kỷ lục cá nhân.** Hiển thị đường chạy tốt nhất của màn/chế độ
    dưới dạng bóng không va chạm, G để tắt. Chỉ lưu cục bộ, không mạng.
18. **Xem lại ngắn.** Mỗi lần qua cổng chiếu ~3,25 s, tô nơi ngã và lúc
    đứng trên bóng. Enter/Space bỏ qua ngay.
19. **Nhá trước cơ chế.** Tới gần cổng thấy gợi ý ngắn về thử thách kế tiếp.
    Màn tập có thẻ kết thúc tương ứng.
20. **Ba chế độ, cùng vật lý.** Assist 7 mạng, Standard 5, Hard 3 mỗi màn.
    Cùng tốc độ, độ nhảy và bước vật lý.

Tệp kỷ lục nhỏ lưu trong `~/.config/rewind-ghost-ledger/` theo mặc định
(Linux), dùng thư mục cấu hình của hệ điều hành. Kỷ lục mới ghi vào
`record-v3-*.bin`; màn đã mở từ bản cũ vẫn mở, còn kỷ lục cũ giữ nguyên
trong tệp v2 riêng vì luật chơi khác nhau. Nếu không ghi được vẫn chơi bình thường. Chạy với `REWIND_SAVE_DIR=""` để không ghi trong phiên; có thể
đặt biến này thành đường dẫn tuyệt đối để dùng dữ liệu kiểm thử riêng.

`check_expansion.odin` kiểm hồi quy gameplay qua cả hai đường,
`rewind.odin` quản lý lịch sử an toàn, `puzzles.odin` quản lý thiết bị,
`recording.odin` xử lý kỷ lục/huy hiệu/replay, `rewind_ui.odin` trình bày
trạng thái tự tua, đặt bóng và tập. Gói phát hành vẫn gồm duy nhất game, mã Odin và README.


## Bản nâng cấp 30 mục

Luật chính giữ nguyên: mỗi lần chết trừ một mạng, đặt một bóng rắn, rồi nhân
vật tự đi lùi theo đường đã đi trong tối đa 5 giây trước đó. Đoạn lùi thường
tối đa 0,75 giây. Tốc độ chuyển động, lực nhảy, 5 màn chính và thứ tự mở màn
không đổi. Không cần Z/X. Chế độ tập, Annex, Weekly và Workshop không ghi
chồng kỷ lục chiến dịch.

| Mục | Nội dung | Thử nhanh |
|---:|---|---|
| 1 | Gợi ý tùy chọn 3 nấc: vật cần xem, chỗ cần nhìn, động tác có thể thử | H trong màn |
| 2 | Sửa sượt mép đầu khi nhảy tối đa 4 px; không thêm tầm nhảy hay xuyên vật | Nhảy sượt góc; kiểm thử `verify_tuning` |
| 3 | Assist vẽ cung nhảy mô phỏng rồi đánh dấu đích nguy hiểm | Chọn Assist bằng M; chỉnh Jump Guide trong F1 |
| 4 | Viền vùng gai chính xác, tín hiệu laser sắp bắn, chế độ kiểm tra hitbox | F3; phòng Last Return |
| 5 | Nhãn và biểu tượng nguyên nhân chết trong cảnh tua | Thử chạm gai hoặc rơi vực |
| 6 | Giữ cùng hướng ở điểm hồi gần bẫy chỉ chặn bước sắp gây chết trong 0,2 giây; nhảy/đổi hướng luôn phản hồi | Thử giữ hướng sau tua |
| 7 | Camera nhìn theo hướng đi; khi tua giữ cả nhân vật và vị trí bóng cũ trong khung nếu đủ chỗ | Màn dài hoặc lùi trước khi đổi hướng |
| 8 | Dấu đáp và âm phân biệt đá, bóng và phà | Nhảy thử ở Night Ferry |
| 9 | Âm tổng hợp khi tua, dừng âm sạch khi bỏ cảnh; tín hiệu sẵn sàng khi tua xong | FX bật; Enter/Space bỏ cảnh |
| 10 | Đổi phím và nút tay cầm, chỉnh deadzone và mẫu một tay | F1; controller Guide hoặc tổ hợp Start/Select |
| 11 | Giảm chuyển động nền/hạt, vẫn giữ nhân vật lùi đầy đủ | F1 → Reduced motion, tách khỏi K |
| 12 | HUD lớn, độ tương phản cao, viền hình khác nhau và letterbox khi đổi kích thước cửa sổ | F1; kéo đổi cỡ cửa sổ |
| 13 | Bóng làm đối trọng cho thang với nấc một/hai bóng | F4 → Counterweight |
| 14 | Bóng một chiều: nhảy lên xuyên từ dưới, đứng được trên mặt trên | F4 → Conductive Rail |
| 15 | Nam châm ray kéo bóng đến vị trí đánh dấu | E cạnh cần gạt trong Conductive Rail |
| 16 | Một bóng dẫn điện nối đồng thời hai đầu tiếp xúc để mở cổng | Conductive Rail |
| 17 | Tia phản xạ đi theo đường nhìn thấy được tới đầu nhận | F4 → The Return Signal |
| 18 | Xem trước bóng sẽ thu hồi, xác nhận lần hai, không hoàn mạng | Shift+E hai lần cạnh bóng trong Annex |
| 19 | Đệm bật giúp lên vùng thử thách cao | The Return Signal |
| 20 | Trường đảo trọng lực cục bộ có mũi tên báo hướng | The Return Signal |
| 21 | Chạm rơ-le rồi đi ngược lại, dùng lại chính bóng cầu trước đó | The Return Signal |
| 22 | Ba phòng phụ tuyển chọn: dạy một ý, biến thể, rồi phối hợp | F4, trái/phải và Enter |
| 23 | Weekly ngoại tuyến xoay 4 phòng thủ công đã kiểm thử theo tuần UTC | F7; F8 đổi biến thể để tập |
| 24 | Chuyện ngắn trong hình khắc; không ngắt điều khiển | N bật/tắt văn khắc màn chính; E ở dấu Archive trong Annex |
| 25 | Đồng hồ thời gian điều khiển thật và split checkpoint, bỏ thời gian xem hiệu ứng | Khi chạy và F5 sau khi qua cổng |
| 26 | Bản đồ nhiệt chết/điểm trở về lưu cục bộ | F5 trong phần tổng kết |
| 27 | So hai đường khác nhau và số bóng/thời gian; không so split khác endpoint | Vượt cả hai đường ở Two Debts, F5 |
| 28 | Xuất dữ liệu phím và dấu phiên bản, phát lại hoặc kiểm tra ngoại tuyến | F6 sau khi qua màn; lệnh bên dưới |
| 29 | Workshop lưới để đặt sàn, gai, phà, cờ, điểm đầu/đích và cặp công tắc–cửa | F2, 0–8 chọn cọ, T thử, Z undo |
| 30 | Kiểm tra điểm đầu/đích và khả năng tiếp cận công tắc khi cửa còn đóng; chứng nhận bằng replay input thắng thật | F2 → Test; qua đích rồi F2/T và Ctrl+S |

**Annex:** bấm E khi đứng sát dấu imprint để đặt bóng; đó là cùng giao dịch
chết+tua của màn thường. Annex có thử không giới hạn. Phòng ba cần chạm
rơ-le trên trần, rồi quay về cổng trái trên chính bóng đã dùng để đi sang.

**Workshop:** chuột trái kéo để vẽ, chuột phải kéo để xóa. Công tắc (7) và
cửa hai ô (8) đi thành một cặp. Trong lượt thử, đứng cạnh công tắc rồi bấm E
để mở cửa. T vào/ra chạy thử;
Ctrl+S lưu phòng và chứng nhận nếu có, Ctrl+O mở bản cục bộ. Một phòng vượt
kiểm tra hình học không có nghĩa đã chắc chắn vượt được; nhãn có proof chỉ
hiện sau khi chuỗi input thực được phát lại và chạm đích.

**Tổng kết:** sau đoạn phát lại ngắn, ghi chú tự mở; Enter tiếp tục, F5
chuyển qua lại. K chỉ bỏ phần chuyển động, không bỏ trang tổng kết.
Các thiết lập hỗ trợ hiện áp dụng trong một phiên chạy.

**Replay:** phím F6 lúc tổng kết chỉ xuất khi có chuỗi input chiến dịch hợp
lệ; dữ liệu nằm ở thư mục `replays` trong thư mục dữ liệu game. Không chia sẻ
tự động. Để mở tệp đã chọn:

```sh
./ghost_ledger --verify-replay /duong-dan/lan-choi.rewind
./ghost_ledger --replay /duong-dan/lan-choi.rewind
```

Tệp replay không phải video và không chạy mã trong tệp. Trình phát xác minh
giới hạn dữ liệu, phiên bản mô phỏng và trạng thái kết thúc. Replays khác phiên
bản bị từ chối thay vì mô phỏng sai. Set `REWIND_SAVE_DIR=""` khi thử mà
không muốn ghi profile. `odin run . -o:none -thread-count:1 -- --verify` chạy kiểm thử Annex, Weekly,
Workshop, nhật ký/replay và toàn bộ chiến dịch; `--smoke` kiểm cửa sổ ẩn.


## Lần 1: bản cài, hồ sơ và gói Linux

Xem [CHANGELOG.md](CHANGELOG.md) cho 30 mục. F11 đổi toàn màn hình, F1
mở cài đặt lưu cục bộ; P rồi Enter/T tập riêng ở checkpoint, Backspace
trở về chiến dịch đang dở. F2 Workshop có các phòng đặt tên; Ctrl+S lưu,
Ctrl+Shift+S lưu tên mới, Ctrl+O mở danh sách. Replay có nút xác nhận
màn/phiên bản, P tạm dừng, S tốc độ chậm, dấu chấm từng tick và mũi tên
trái/phải tìm sự kiện chết hoặc checkpoint.

Từ kho Git có Odin/Raylib cùng phiên bản:

```sh
scripts/stage_release.sh HEAD
```

Script xây từ cây mã Git sạch, thử checksum và chạy executable tách riêng.
Gói xuất trong `dist/`, không được đưa lên Git. Game không cần tải tài
nguyên từ mạng hay từ thư mục dự án. `SHA256SUMS` đối chiếu nội dung khi giải
nén; `BUILD_SOURCE_TREE` ghi lại cây Git đã dùng. `REWIND_QA_XVFB` có thể trỏ
đến Xvfb để chạy thêm bài kiểm thử hai lần chết bằng phím trên màn hình ảo.

## Lần 2: tập kỹ năng, Workshop và replay

- Ở hub dùng trái/phải, tay cầm hoặc chuột chọn **Chiến dịch**, **Luyện tập**,
  **Workshop**, **Annex** hoặc **Hằng tuần**. Trong Luyện tập, **F3** mở ba
  bài luôn có sẵn: đổi hướng giữa cú nhảy, canh phà và đặt rồi leo lên bóng
  thật. **Enter** chơi lại khi xong, **Backspace** quay lại danh sách.
- **F8** chỉ làm chậm thời gian thực trong bài tập/phòng luyện thường: vật lý
  vẫn tính 120 bước mỗi giây mô phỏng, hiệu ứng tua không bị kéo dài. **F9**
  lưu đúng chỗ đang đứng an toàn, kể cả trên phà/bóng; **F10** khôi phục
  cả thời điểm, thiết bị, bóng và lịch sử của lượt tập. Dấu chỉ sống trong RAM
  của lượt hiện tại. Sau F10, lượt đó không ghi kỷ lục/replay. Bộ đếm giữ lại
  số lần rời mặt đỡ và số lần đáp an toàn không chết trong cùng cú.
- **F1** có tùy chọn HUD gọn, tắt nháy, âm lượng tổng/menu/game riêng và ô
  xem trước chữ lớn/tương phản. Khi tạm dừng, camera quan sát không làm chạy
  đồng hồ, phà hay nhân vật. **R** hỏi trước khi chơi lại màn.
- Trong **F2 Workshop**: **L** vẽ đoạn thẳng, **I** hút mẫu, **M** lật vùng
  đã sao chép (kể cả hướng phà). **Ctrl+O** tìm phòng theo tên, **Ctrl+R**
  đổi tên phòng đã lưu, **Ctrl+E** xuất và **Ctrl+I** nhập bản sao JSON
  trong thư mục cục bộ `workshop-share`; không
  ghi đè tên đang có. Không có tải lên hay chia sẻ mạng.
- Trong phát lại, **B** đặt mốc, **N** đặt tên mốc đang chọn, **lên/xuống**
  chọn, **J** nhảy tới đó. Trong ghi chú sau khi qua màn, **F8** xem đoạn
  đang chọn, **F9** xuất CSV cục bộ, **F10** so hai đường Two Debts đã ghi;
  so sánh không tự đồng nhất hai checkpoint khác nhau.

`dist/rewind-lan-2` và `dist/rewind-lan-2-linux-x86_64.tar.gz` là bản cài
Linux x86-64 của lần 2; giữ nguyên gói lần 1. Việc dựng bản phát hành kiểm
digest của cùng một replay trên hai cây nguồn sạch; tạo hồ sơ giả bằng đúng
mã lần 1, mở hồ sơ/replay cũ bằng bản mới và so toàn bộ byte, không dùng hồ sơ
thật. Xem [CHANGELOG.md](CHANGELOG.md) cho bảng đủ 30 thay đổi.

## Lần 3: Ga Gió

Ở hub chọn **Ga Gió / Wind Station**, hoặc bấm **F12**. Bảy phòng chơi theo
thứ tự bất kỳ, không cần vượt chiến dịch. Đọc mũi tên gió trước khi nhảy,
canh vết nứt trên bục, tìm **hình thoi** nếu muốn băng chuyền chở bóng.
Trên băng có hình thoi, bấm **E** (hoặc nút tương tác đã gán) để để bóng rắn
tại chỗ và tự tua; bóng di chuyển khi trở lại điều khiển. Hãy đứng tránh
đường băng hoặc nhảy lên bóng. **H** hiện gợi ý riêng theo phòng.

Thời gian thiết bị không trôi trong đoạn hiệu ứng tua; tới lúc chơi tiếp, bục
vẫn sập nếu đã sập, bóng giữ đúng trạng thái hiện tại. **R** xác nhận khởi
động lại màn để đặt lại thiết bị. Trong **F2 Workshop**, **W** chọn gió,
**C** chọn bục, **G** chọn băng; dùng phím mũi tên và **[ / ]** để chọn
cấu hình. Lưu/import/export vẫn là JSON cục bộ; bản 4 hiểu cả phòng cũ.

Sau khi qua cổng, **F6** xuất replay; nút trái/phải trong trình xem nhảy
qua các sự kiện thật như bục sập và bóng bắt đầu được băng chở. Dữ liệu Ga Gió
nằm riêng theo phòng 101–107 trong thư mục con `ga-gio` của hồ sơ cục bộ.
Không có lượt Ga Gió nào đổi thành tích hay mở khóa chiến dịch.

`dist/rewind-lan-3` và `dist/rewind-lan-3-linux-x86_64.tar.gz` là gói Linux
x86-64 lần 3. Bản phát hành chạy đủ bảy phòng mới và 15 lượt cũ; mô phỏng
lại replay phòng 1/4 từ đúng mã lần 1/2. Các gói lần trước được giữ nguyên.

## Lần 4: Sổ Hành trình và Thử thách

**J** mở Sổ Hành trình từ hub; dùng phím, tay cầm hoặc chuột để chọn phòng.
**/** bật tìm kiếm không cần dấu, **E** ghim theo nút tương tác, và nút
**Chơi lại** trong sổ mở phòng gần nhất. Ở Pause chỉ xem sổ, không thay lượt
đang dở. Phòng chiến dịch mở từ sổ đi vào Luyện tập, không sửa tiến độ.

**F5** ở hub mở ba thử thách: một bóng đi phà trên ở Hai Món Nợ; chạy
Ga Gió 101 trong 4,33 giây điều khiển; hoặc qua Ga Gió 103 trong ba cú nhảy
mà không hồi về cờ. Ba giây đếm ngược, tạm dừng và lúc xem tua không tính
vào giờ. Chạm cổng chưa đủ: bảng kết quả hiện mỗi điều kiện đạt hay trượt.
**Enter** thử lại, **Backspace** về danh sách.

**Ctrl+J** trong Workshop thêm ghi chú và giới hạn của tác giả. Tab đổi ô,
Delete đặt vô hạn, Enter xuống dòng trong ghi chú và Ctrl+Enter áp dụng;
Ctrl+S lưu phòng. Ctrl+O/Ctrl+I tìm theo tên và thẻ cơ chế. Phòng JSON v5
phân biệt chứng minh tới cổng với chứng minh đạt luật, vẫn đọc phòng cũ.

Kết quả nằm riêng dưới thư mục cục bộ `challenges`, so với kỷ lục cùng
màn, bố cục và luật. **F7** xuất thẻ tóm tắt cục bộ, không kèm tên người chơi
hay input. **Shift+F7** mới kèm replay của lượt đạt; với Workshop, replay
này có kèm hình học để người nhận tái mô phỏng, nhưng bỏ tên và ghi chú
tác giả. Không có tải lên. Đây không phải chứng chỉ trực tuyến.
`./ghost_ledger --verify-replay FILE` chạy lại các phím với đúng luật và
từ chối kết quả giả hoặc lượt tới cổng nhưng trượt.

Bản Linux lần 4: `dist/rewind-lan-4-linux-x86_64.tar.gz`. Giữ nguyên các bản
trước và hỗ trợ replay chiến dịch lần 1–3 cùng replay Ga Gió lần 3.

## Lần 5: Kiểm tra hiệu năng

**Ctrl+F12** bật/tắt biểu đồ. **F1** chọn giới hạn khung hình 30/60/120,
thử cấu hình Thấp/Đầy đủ trên cùng cảnh, chỉnh hạt và nền cuộn riêng, hoặc
xuất CSV vào thư mục đang chạy sau khi đã lấy mẫu. Các cột là thời gian
cập nhật, gửi lệnh vẽ và trình bày/chờ giới hạn khung hình; không phải
phép đo GPU trực tiếp. Không ghi tên, input hay profile vào CSV.

Workshop kiểm replay dài theo từng phần và có thể hủy khi đang kiểm; replay
mở bằng tệp cũng cho hủy khi tìm đến vị trí xa. **F5** trong danh sách
Workshop làm mới cache mà không làm mất phòng đã lưu.

Ở chất lượng đầy đủ, gói phát hành so ảnh mặc định lan 4/lan 5 từng pixel.
Benchmark cố định chạy cùng máy/cảnh, mỗi lần 240 khung sau giai đoạn làm
ấm, có đồng bộ OpenGL. Xem `docs/performance-lan5.md` cho số đo và giới hạn;
không suy từ benchmark này rằng mục tiêu 60 FPS luôn đạt.

## Lần 10: Tạm lưu chiến dịch và bản nháp Workshop

- **P → F10** trong chiến dịch để tạm lưu và về hub; hoặc bấm **Lưu và
  thoát**. Có thể lưu cả lúc đang ở giữa cú nhảy nếu đã tạm dừng. Không lưu
  khi đang tua, ở kết quả, hoặc từ Luyện tập/Thử thách/Workshop.
- **F10** ở hub hoặc bấm **Tiếp tục** mở bản lưu theo độ khó hiện tại.
  **M** đổi độ khó. Mỗi độ khó giữ bản lưu tay mới nhất và một bản tay
  trước đó; game dùng bản trước nếu bản mới không xác minh được. Không
  lấy việc có bản lưu thay cho mở khóa hợp lệ trong hồ sơ.
- **F8** trong Pause bật tự lưu tại cột mốc an toàn *mới kích hoạt*. Mặc
  định tắt ở mỗi lần mở game. Bản tự lưu riêng là dự phòng; không thay
  hai bản lưu tay hay được ghi thêm khi quay lại cột đã bật.
- Nếu không xác minh được, game giữ tệp nguyên trạng. Có thể quay lại
  hoặc xác nhận chơi lượt mới mà không hủy bản lưu. **F9** trên thẻ có
  lượt lưu hợp lệ mở xác nhận xóa các bản lưu của đúng độ khó đó; mặc
  định là hủy. Kỷ lục và các độ khó khác không bị xóa.
- Trong **F2 Workshop**, **Ctrl+F7** ghi bản nháp, **Ctrl+F8** xem trước
  và mở lại. Bản nháp độc lập với phòng đã lưu, không kèm giấy chứng
  minh; kiểm tra lại đường đi trước khi xuất bản hoặc chia sẻ.

Tạm lưu cục bộ nằm trong `campaign-suspend/<độ-khó>` của hồ sơ, giữ đầu
vào hữu hạn của phòng hiện tại cùng dấu xác minh đúng bản game/bố cục.
Khi tiếp tục, game chạy lại đầu vào ở 120 Hz để tái tạo vị trí, vận tốc,
pha thiết bị, mốc an toàn, mạng, bóng và lịch sử tua; không nạp ảnh bộ
nhớ hay tự cấp kỷ lục. Hiệu ứng và bộ đệm nhập phím lúc tạm dừng không
thuộc bản lưu. Bản tạm lưu khác phiên bản có thể không dùng được; hãy
giữ bản chạy tương ứng nếu cần tiếp tục lâu dài. Replay cũ vẫn được
kiểm theo định dạng riêng.

`dist/rewind-lan-10` và `dist/rewind-lan-10-linux-x86_64.tar.gz` là bản
Linux x86-64; xem [CHANGELOG.md](CHANGELOG.md) cho toàn bộ 30 mục.

## Lần 11: Ga Cáp

**Ctrl+F8** hoặc thẻ **Ga Cáp** ở hub mở bảy phòng 501–507. Chọn phòng
rồi **Enter** để chơi; **Tab** để luyện không ghi hồ sơ. Trong phòng, tới
gần đầu cáp rồi nhấn **E** để bám. **Space** nhảy khỏi cáp; **E** buông
sớm; tới cuối tuyến sẽ tự buông. Cả ba cách có quán tính thật, nên nhìn
chỗ đáp. Giữ phím đi không tự bám cáp hay luồn qua vật cản.

**E** ở cần gạt đổi nhánh cho lượt bám tiếp theo. Ở bệ có đánh dấu,
một bóng đặc giữ đúng nhánh được nối với bệ đó. Khi chết, chân tay và
tư thế bám trong đoạn tua đi ngược theo đường thật; công tắc và bóng
không tua theo. Nếu nhánh cũ không còn an toàn, game chỉ thử trả về tư
thế đã đi qua và còn an toàn, hoặc về mốc khi không có tư thế phù hợp.

Trong **F2 Workshop**, **K** chọn cáp, **J** đổi loại điểm (đầu, cuối chính,
cuối phụ, cần gạt, bệ bóng), **, / .** chọn đường cáp, **↑ / ↓** đổi nhóm
nhánh, **[ / ]** chỉnh thời gian đi. Chỉ phòng có cáp dùng JSON v8. Sửa
tuyến/nhánh/thời gian đòi kiểm lại đường đi; cảnh báo điểm đáp không thay
được một lần chơi thử.

**F6** ở phần xem kết quả lưu replay Ga Cáp cục bộ; kết quả và replay
ở phạm vi `ga-cap/room-50X`, riêng với chiến dịch. Replay RWL1 kiểm lại
tuyến, bố cục, input, nhánh được chọn và mốc buông. Các replay cũ đã thử
vẫn chạy. Tệp tạm lưu chiến dịch lần 10 giữ nguyên và cần chạy đúng bản
lần 10 để mở; không tự chuyển đổi hoặc xóa nó.

Bản chạy Linux x86-64: `dist/rewind-lan-11`, gói đầy đủ
`dist/rewind-lan-11-linux-x86_64.tar.gz`.

## Lần 12: Chuyển lượt tạm lưu và tiếng Việt có dấu

Giao diện mới mặc định **Tiếng Việt** ở hồ sơ chưa chọn ngôn ngữ. Vào
**F1 → Ngôn ngữ** để chọn **Tiếng Việt** hoặc **English**. Bản này giữ
thiết lập tiếng Anh đã lưu, không đổi bàn phím, vật lý hay số mạng.

Để chuyển bản tạm lưu của **LAN10 hoặc LAN11** từ một hồ sơ Rewind quản lý
sang **hồ sơ mới**, trước hết thoát game ở hồ sơ nguồn:

```bash
python3 scripts/rewind_profiles.py migrate-campaign ten-cu ten-moi standard --preview
python3 scripts/rewind_profiles.py migrate-campaign ten-cu ten-moi standard --commit TOKEN_TU_PREVIEW
python3 scripts/rewind_profiles.py launch ten-moi rewind-lan-12
```

Hai lệnh đầu **không chạy game**. Sau khi kiểm dấu vết ở bước xem trước,
dùng đúng token và cùng lựa chọn. Lệnh thứ hai chỉ tạo tên mới, không đè
hay đổi hồ sơ nguồn. Trong game mới, dùng **F10** ở hub để tiếp tục.
Dùng `hard` hoặc `assist` cho độ khó khác; chọn rõ `--revision previous`
hoặc `--revision auto` nếu không muốn bản tay mới nhất. Không có tự động
lùi sang bản khác. Nếu đang dùng hồ sơ mặc định ngoài bộ quản lý, có thể
`snapshot-default` rồi `restore` vào một hồ sơ tên mới làm nguồn trước.

Mặc định không sao chép kỷ lục, nhật ký, replay, Workshop hoặc thiết lập.
`--include-best` chỉ chép kỷ lục vừa được tái tạo từ replay Campaign đã
đến cổng thật, đúng độ khó và theo thứ tự liên tiếp. Nếu đang dở ở màn
sau, phải có đủ bằng chứng độc lập cho các màn trước; bản tạm lưu không
tự cấp quyền vào màn. Thiếu bằng chứng hoặc khác bố cục/trạng thái thì
không tạo hồ sơ đích. Có thể mở lại dữ liệu nguyên gốc bằng bản LAN10
hoặc LAN11 tương ứng khi chưa chuyển được.

Workshop chuyển riêng bằng `--workshop-transfer --rooms --room NAME`
hoặc `--workshop-transfer --drafts --draft NAME` cùng đường dẫn hồ sơ
nguồn/đích và bước xem trước. Chỉ định `--include-replay` riêng khi cần
chứng minh cho phòng; bản nháp không mang chứng nhận. Chi tiết ở
[CHANGELOG.md](CHANGELOG.md).

Bản Linux x86-64: `dist/rewind-lan-12` và
`dist/rewind-lan-12-linux-x86_64.tar.gz`.
