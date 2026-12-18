# Bản đồ mã nguồn Rewind

Bắt đầu ở đây nếu bạn biết muốn sửa **cơ chế nào**, nhưng chưa biết tệp
nào phụ trách. Chạy các lệnh bên dưới từ thư mục gốc của dự án.

## Các phần nối với nhau thế nào?

```mermaid
flowchart TD
    App["main.odin<br/>Điểm chạy duy nhất"] --> Game["src/game<br/>Game, vòng lặp, adapter"]
    Game --> World["src/geometry · src/timing · src/chapters<br/>Hình học, thời gian mô phỏng, tên và mục tiêu màn"]
    Game --> UI["src/ui<br/>Chữ, bố cục, biểu tượng"]
    Game --> Workshop["src/workshop<br/>Dữ liệu và quy tắc phòng"]
    Game --> Replay["src/replay<br/>Định dạng và lệnh đã ghi"]
    Game --> Profile["src/profile<br/>Tên, phạm vi và phiên bản lưu"]
    Game --> Story["src/story<br/>Lời thoại và tên chương, không có trạng thái trò chơi"]
    Tools["scripts/<br/>Công cụ kiểm, tạo bản phát hành và quản lý hồ sơ"] -. "chạy bản đã chọn hoặc gửi dữ liệu để đối chiếu" .-> App
    Tools --> Disk["Hồ sơ cục bộ"]
    Game --> Disk
```

Đọc mũi tên từ bên gọi sang bên được dùng. Các package `src/ui`,
`src/workshop`, `src/replay`, `src/profile` và `src/story` **không nhập ngược**
`src/game`. Chúng sở hữu phần quy tắc có thể kiểm độc lập, không sở hữu
con trỏ `Game`. Các quy tắc thực sự cần va chạm, đồng hồ thiết bị, xác
minh replay bằng mô phỏng hoặc quyền đọc/ghi vẫn ở adapter trong
`src/game/`. `src/ui` có dùng Raylib; đây không phải lớp UI chạy không
cần thư viện đồ họa.

Truyện Năm giây còn lại dùng dữ liệu hai ngôn ngữ thuần ở
`src/story`. Phiên truyện, chốt cổng và lớp vẽ riêng ở
`src/game/story_*.odin`. Truyện đi qua bộ mô phỏng/va chạm bình
thường, nhưng không nhập ngược vào mã mô phỏng, replay hay hồ sơ.

1. [Điểm chạy](../main.odin) gọi [vòng lặp game](../src/game/main.odin).
   Vòng lặp đọc phím/tay cầm rồi chạy mô phỏng bước cố định **120 Hz**.
   Vẽ mỗi khung và phát lại hình ảnh tua ngược không phải lượt mô phỏng mới.
2. [Game](../src/game/game.odin) giữ thứ tự từng bước: cập nhật thế giới,
   di chuyển, va chạm, cột mốc và cổng. [Rewind](../src/game/rewind.odin)
   chọn lại chỗ đứng an toàn; bóng và các thiết bị vẫn thuộc thế giới hiện tại.
3. Có hai đường vào game: thao tác của người chơi và chuỗi lệnh đã ghi.
   [Recorder/viewer](../src/game/record_replay.odin) phải chạy đúng mô
   phỏng để chứng minh kết quả, không chỉ kiểm được checksum.
4. [Công cụ hồ sơ](../scripts/rewind_profiles.py) làm việc với các hồ sơ
   riêng đã chọn. Quản lý khóa, giới hạn tệp, xem trước và công bố tên mới
   không thuộc package [profile](../src/profile/), nơi chỉ xử lý tên và đường dẫn thuần.

## Muốn sửa gì, bắt đầu ở đâu?

| Muốn thay đổi | Tệp / thư mục nên mở trước | Kiểm gì sau khi sửa? |
| --- | --- | --- |
| Phím, menu, tạm dừng, cửa sổ | [main.odin của game](../src/game/main.odin), [access_input.odin](../src/game/access_input.odin), [settings_controls.odin](../src/game/settings_controls.odin) | Mở bằng phím thật, cả hub và khi đang chơi. |
| Nhảy, đẩy bóng, va cạnh | [player.odin](../src/game/player.odin), [corpse.odin](../src/game/corpse.odin), [geometry](../src/geometry/) | Rơi cạnh dốc/bóng, nhảy lại, không xuyên tường; chạy full verifier. |
| Thời gian tua, đường tua, vị trí hồi sinh | [rewind.odin](../src/game/rewind.odin), [timing](../src/timing/), [rewind_ui.odin](../src/game/rewind_ui.odin) | Nhìn nhân vật đi ngược đường cũ; kiểm cả bóng mới và phà đã di chuyển. |
| Bố cục 5 màn Chiến dịch | [level.odin](../src/game/level.odin); tên và mục tiêu ở [catalog.odin](../src/chapters/catalog.odin) | Cổng đến được bằng điều khiển thật, không phá cột mốc hay độ khó. |
| Sổ Trạm và ranh giới chương truyện | [story_runtime.odin](../src/game/story_runtime.odin), [story_receipt.odin](../src/game/story_receipt.odin), [story_journal.odin](../src/game/story_journal.odin), [earned.odin](../src/story/earned.odin) | Qua cổng thật rồi đóng đúng đoạn thoại, khởi động mới, giấu nội dung chưa mở, chơi lại không ghi. |
| Tập lại đúng chỗ vấp | [trip_observe.odin](../src/game/trip_observe.odin), [trip_session.odin](../src/game/trip_session.odin), [trip_input.odin](../src/game/trip_input.odin) | Quan sát sau bước thật, không giữ phím; tập rồi trở lại chính xác và không đổi replay cũ. |
| Bàn thử hai vai | [ferry_desk.odin](../src/game/ferry_desk.odin), [ferry_key_probe.odin](../src/game/ferry_key_probe.odin) | So từng mẫu phím thật, mất tiêu điểm phải nhả phím, không đổi chọn phòng, không ghi hồ sơ. |
| Ga Đổi Bến | [ferry_physics.odin](../src/game/ferry_physics.odin), [ferry_runtime.odin](../src/game/ferry_runtime.odin), [record_ferry.odin](../src/game/record_ferry.odin) | Giữ chân người chạy, đích/mép thật khi đổi bến và tua; kiểm hai kênh input và hai tiến độ riêng. |
| Xưởng Quán Tính | [momentum_physics.odin](../src/game/momentum_physics.odin), [momentum_progress.odin](../src/game/momentum_progress.odin), [record_momentum.odin](../src/game/record_momentum.odin) | Tách đúng vật liệu theo chân đỡ, giữ vận tốc ở mốc an toàn thật, thử cả hai lối và kiểm replay cũ. |
| Một phòng tùy chọn | Các tệp `*_rooms.odin` trong [game](../src/game/) và bài đi mẫu `*_walkthrough.odin` cùng chủ đề; ví dụ [Ga Cáp](../src/game/cable_rooms.odin) | Chạy verifier cho phòng đó, thử cả đường phụ và đường sai. |
| Cơ chế chồng nhau hoặc chọn đích E | [mixed.odin](../src/game/mixed.odin) chốt đích theo tầm thật; [game.odin](../src/game/game.odin) đưa đích vào đúng bước thiết bị. | So preview với thiết bị thật nhận E, thử đứng hai phía và xem lại replay phối hợp. |
| Chữ Việt, độ tương phản, biểu tượng | [typeface.odin](../src/ui/typeface.odin), [vietnamese.odin](../src/ui/vietnamese.odin), [icons.odin](../src/ui/icons.odin); gắn vào màn ở [ui_type.odin](../src/game/ui_type.odin), [hud.odin](../src/game/hud.odin) | Với khổ mặc định và cửa sổ nhỏ, không mất dấu, không đè chữ. |
| Ô/tên/ghi chú/thành phần Workshop, định dạng JSON | [Workshop](../src/workshop/) (ví dụ [wire.odin](../src/workshop/wire.odin)); ngữ cảnh, thử phòng, đọc ghi ở [editor.odin](../src/game/editor.odin) và [editor_file.odin](../src/game/editor_file.odin) | Kiểm tệp hợp lệ, tệp lỗi và proof chơi qua phòng. |
| Mã lệnh, đọc và so replay | [replay](../src/replay/), [record_replay.odin](../src/game/record_replay.odin), [record_viewer.odin](../src/game/record_viewer.odin) | So dấu vân tay kết thúc và mở replay từ bản phát hành cũ. |
| Tên/phạm vi hồ sơ và ô tạm lưu | [policy.odin](../src/profile/policy.odin), [profile_help_model.odin](../src/game/profile_help_model.odin), [suspend_store.odin](../src/game/suspend_store.odin) | Kiểm tên sai, ô sai độ khó, thao tác xem trước và tệp gốc không đổi. |
| Chuyển lượt tạm lưu hoặc kiểm hồ sơ | [suspend_migrate.odin](../src/game/suspend_migrate.odin) + [rewind_profiles.py](../scripts/rewind_profiles.py) | Chạy hồ sơ thử riêng, từ chối dữ liệu lạ, xác minh rồi mới ghi tên mới. |
| Dựng/chạy kiểm thử/gói Linux | [scripts/](../scripts/) và [stage_release.sh](../scripts/stage_release.sh) | Test từ gói đã giải nén; binary phải chạy độc lập với cây mã nguồn. |

## Kiểm tra nhanh, không ghi vào hồ sơ đang chơi

```sh
odin check . -vet -warnings-as-errors
odin test src/geometry -vet -warnings-as-errors
odin test src/timing -vet -warnings-as-errors
odin test src/chapters -vet -warnings-as-errors
odin test src/profile -vet -warnings-as-errors
odin test src/workshop -vet -warnings-as-errors
odin test src/replay -vet -warnings-as-errors
odin check src/ui -no-entry-point -vet -warnings-as-errors
REWIND_SAVE_DIR='' odin run . -o:none -thread-count:1 -- --verify
```

Để thử chính phần Ga Cáp, đổi `--verify` thành `--verify-cable`. Các
kiểm tra giao diện dùng màn hình Xvfb riêng và thư mục hồ sơ tạm.
Công cụ hồ sơ giữ các lệnh công khai ở `scripts/rewind_profiles.py`.
[QA](../scripts/qa/) chứa kiểm thử bằng phím thật và kiểm tệp; [release](../scripts/release/)
chứa các bước dựng và kiểm gói. Điểm chạy công khai để dựng gói vẫn là
`scripts/stage_release.sh`. Xem [hướng dẫn hồ sơ an toàn](profile-safety.md) về `--vault`, snapshot,
audit và phục hồi theo tên khác. Đổi cấu trúc mã không đổi nơi lưu mặc
định. Chơi bình thường có thể ghi tiến độ; chỉ các đường kiểm/xem trước
được thiết kế chỉ đọc mới có cam kết tương ứng.

Khi sửa vật lý, dữ liệu màn hoặc định dạng replay, đừng thay phiên bản
được ghi trong tệp cũ để ép mở. [Fingerprint](../src/game/engine_fingerprint.odin)
bỏ qua khác biệt do đổi khai báo package. [Cầu nối định danh LAN13](../src/game/engine_identity.odin)
chỉ giữ mã LAN12 khi toàn bộ dấu vân tay của các tệp đã tách khớp
chính xác. Thay đổi phần mô phỏng hoặc dữ liệu sau đó vẫn cần
đối chiếu bản cũ qua bộ kiểm replay/migration và gói bản phát hành.
