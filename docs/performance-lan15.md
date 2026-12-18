# Đo tỷ lệ cảnh trong LAN15

50% nghĩa là giảm một nửa **rộng và cao** của lớp cảnh, không phải giảm FPS.
100% giữ đường vẽ cũ. HUD luôn được vẽ ở 1280×720 logic, trước phép đặt
vào cửa sổ. Các phép chiếu, va chạm, lịch sử và nhịp mô phỏng vẫn 120 Hz.

Từ thư mục gốc hoặc gói đã giải nén, trên Linux có X11/OpenGL:

```sh
./ghost_ledger --benchmark --scale 100
./ghost_ledger --benchmark --scale 75
./ghost_ledger --benchmark --scale 50
./ghost_ledger --verify-render-scale
```

Để lặp theo cùng giao thức dùng một Xvfb riêng và cùng driver GL:

```sh
python3 -B scripts/qa/verify_scale_fifteen.py --game ./ghost_ledger --xvfb Xvfb --repeat 3
```

Cần `glxinfo` ngoài Xvfb. Script giữ hạt và thị sai ở mức đầy đủ, cùng
cảnh Last Return đông bóng, dùng cùng khung HUD, tắt giới hạn FPS và đo
đến khi GL đã hoàn tất. Kết quả tính p50, p95 và tỷ lệ khung mất hơn
16,7 ms từ mẫu thô. Đó là **thời gian thực theo đồng hồ**, gồm cả phần CPU
và chờ GL, không phải thời gian riêng của GPU hoặc cam kết FPS khi chơi.

Auto khi chơi dùng mẫu thưa sau khi gửi lệnh và đợi GL hoàn tất, trước
trình bày và trước giới hạn FPS. Auto không ghi tỷ lệ mỗi lần chọn lại;
thiếu khả năng đo thì dùng tỷ lệ được chọn. Kiểm thử vòng đời đệm chỉ đếm
đệm cảnh giảm kích thước (tối đa hai đệm tạm lúc thay), không đo VRAM/RSS
toàn tiến trình. Các bài kiểm không dùng hồ sơ cá nhân.
