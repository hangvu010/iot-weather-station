# Hướng dẫn demo cuối kỳ — Trạm thời tiết + BMP280

Thời lượng gợi ý: **8–12 phút**. Giữ luồng demo giữa kỳ (ổn định), nhấn mạnh **tính năng mới**.

---

## Chuẩn bị (trước khi thầy tới)

1. Uno + Wemos đã nạp firmware mới; Serial Uno thấy `BMP280: OK`.
2. LCD xoay được tới trang **Ap suat** (số hPa).
3. Điện thoại mở app, Firebase có bản ghi `pressure` / `pressure_delta`.
4. Bật công tắc **Thông báo** trên app (và quyền thông báo Android).
5. Que nước khô; để sẵn bình nước / khăn ướt để demo mưa.

Thư viện Arduino: **Adafruit BMP280**.

---

## Kịch bản nói (gợi ý)

### 1. Mở đầu (1 phút)
- Đây là trạm thời tiết cục bộ: Uno đo → Wemos phân loại → Firebase → app.
- Giữa kỳ đã demo 4 cảm biến; cuối kỳ **thêm BMP280** vì thầy góp ý còn ít tính năng.

### 2. Phần cứng mới (1–2 phút)
- Chỉ BMP280 trên I2C (SDA/SCL chung LCD).
- LCD trang áp suất; app ô **Áp suất (hPa)** và dòng xu hướng ΔP.

### 3. Vì sao cần áp suất (1 phút)
- Áp suất giảm thường báo hệ thống xấu sắp tới.
- Que nước chỉ biết khi đã mưa; áp suất giúp **báo sớm**.
- Ngưỡng firmware: ẩm ≥ 80% và ΔP ≤ −1.5 hPa → `pre_rain` (hoặc luật cũ ẩm+tối+đang tối thêm).

### 4. Demo trạng thái quen thuộc (2–3 phút) — giữ điểm giữa kỳ
- Trời khô / nắng hoặc mây: banner tương ứng.
- Nhúng que nước nhẹ → **đang mưa**, còi / thông báo.
- (Tuỳ chọn) nước cao → **ngập**.

### 5. Demo tính năng mới — áp suất / sắp mưa (2–3 phút)
- Que khô, để trạm chạy đủ để có `pressure_delta`.
- Nếu điều kiện ẩm cao + ΔP đủ âm (hoặc mô tả / log Serial): banner **SẮP CÓ MƯA DÔNG**, message có thể nhắc áp suất giảm.
- App / nền: thông báo **ÁP SUẤT ĐANG GIẢM** (một lần cho đến khi ΔP hết ngưỡng).
- Nhấn mạnh: cảnh báo **trước** khi que ướt.

> Nếu phòng máy điều hòa làm ΔP khó đạt: giải thích đúng ngưỡng trong code + show `pressure` / `pressure_delta` trên Firebase hoặc Serial; thầy vẫn thấy pipeline đầy đủ.

### 6. Cảnh báo nền (1 phút)
- Tắt app (hoặc khóa màn hình), để dịch vụ theo dõi; nhắc lại mưa / sắp mưa / áp suất vẫn báo được.

### 7. Kết (30 giây)
- Tóm tắt: thêm cảm biến + thuật toán xu hướng + UI/cảnh báo; báo cáo trong `bao-cao-cuoi-ky.md`.

---

## Checklist khi thầy hỏi

| Câu hỏi | Trả lời ngắn |
|---------|----------------|
| Đo thế nào? | BMP280 I2C, `readPressure()/100` → hPa |
| Gửi đi đâu? | UART field `P:` → Wemos → Firebase `pressure` |
| Sắp mưa thế nào? | classify: ẩm+tối+đang tối **hoặc** ẩm≥80 + ΔP≤−1.5 |
| Sao không hiệu chỉnh độ cao? | Dùng xu hướng tương đối, trạm cố định |

---

## Sự cố thường gặp

- `BMP280: KHONG THAY` → sai địa chỉ / dây SDA-SCL / thiếu 3.3V.
- App hiện `—` ở áp suất → `pressure_error` true hoặc chưa nạp firmware Uno mới.
- Không thấy ΔP → cần vài mẫu, mẫu tham chiếu phải ≥ 30 giây tuổi trên Wemos.
