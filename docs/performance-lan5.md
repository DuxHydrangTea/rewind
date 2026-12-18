# Kiểm tra hiệu năng Rewind lần 5

- Cùng máy, phiên đồ họa, viewport 1280×720, chất lượng mặc định đầy đủ.
- Cùng cảnh Last Return: 12 bóng rắn, 1 bóng mờ, 42 hạt nền và 32 mảnh vụn.
- Khóa FPS tắt khi đo, có `glFinish`; 50 khung làm nóng, 240 khung đo mỗi lần.
- Dùng bản nguồn lan 4 nguyên trạng, chỉ thêm đếm số khung quá 16,7 ms *sau*
  vòng đo. Bảng dưới là phép đo trên một bản ứng viên. Thứ tự ba cặp: cũ→mới, mới→cũ, cũ→mới. Không dùng hồ sơ thật.

| Cặp | Lan 4 p50 | Lan 5 p50 | Lan 4 p95 | Lan 5 p95 | Trên 16,7 ms |
|---:|---:|---:|---:|---:|---:|
| 1 | 17,849 ms | 19,270 ms | 18,825 ms | 23,409 ms | 100% cả hai |
| 2 | 19,927 ms | 19,182 ms | 23,745 ms | 22,265 ms | 100% cả hai |
| 3 | 19,805 ms | 19,274 ms | 24,002 ms | 23,275 ms | 100% cả hai |

Trung vị giữa các lượt: p50 **19,805 → 19,270 ms**, p95 **23,745 → 23,275
ms**. Hai cặp tốt hơn, một cặp xấu hơn; sai khác nhỏ hơn độ dao động giữa
lượt, nên **chưa có bằng chứng về tốc độ tăng ổn định** hay giữ được 60 FPS
ở cảnh dày. Ba ảnh mặc định (menu, đoạn đầu và cuối) khớp toàn bộ pixel.

Có thể chạy lại `scripts/compare_perf_round_five.sh` cùng thư mục tạm,
hoặc dựng từ Git tree đã kiểm bằng `REWIND_QA_COMPARE=1 bash scripts/stage_release.sh`.
Các số trên không nói lên hiệu năng của máy khác hoặc cảnh khác.
