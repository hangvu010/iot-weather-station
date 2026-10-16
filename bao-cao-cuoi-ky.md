# Báo cáo cuối kỳ — Trạm thời tiết khôn (có BMP280)

> File Markdown để dán sang Word. Thêm ảnh lắp cảm biến / ảnh app vào các chỗ ghi **[Ảnh]**.

## 1. Giới thiệu

### 1.1. Mục tiêu
Xây dựng trạm quan trắc thời tiết cục bộ: đo tại chỗ, phân loại trạng thái (nắng / mây / sắp mưa / mưa / ngập), đẩy dữ liệu lên Firebase và hiển thị + cảnh báo trên ứng dụng Android.

### 1.2. So với giữa kỳ
Giữa kỳ sản phẩm đã hoạt động (demo cảm biến DHT11, LDR, mực nước, LCD, Wemos, Firebase, app cảnh báo) nhưng còn **ít tính năng** (điểm 7.6/10).

Cuối kỳ bổ sung:
- Cảm biến **BMP280** (áp suất không khí)
- Dùng **xu hướng áp suất** để phát hiện **sắp mưa sớm hơn** (trước khi que nước ướt)
- Ô áp suất trên app và trang LCD mới
- Cảnh báo “áp suất đang giảm” (app foreground + dịch vụ Android nền)

### 1.3. Phạm vi
Chỉ dùng số đo tại trạm. Không dự báo theo vùng hay API thời tiết ngoài.

---

## 2. Kiến trúc hệ thống

```
BMP280 + DHT11 + LDR + cảm biến nước + LCD + còi
        │  (Arduino Uno)
        │  UART 9600, khung T|H|L|W|M|P|F|N|X
        ▼
   Wemos D1 Mini  ──WiFi──►  Firebase Realtime Database (/current_weather)
        │                            │
        │ trạng thái S|R|C           ├── Flutter app (banner, số đo, thông báo)
        └────────────────────────────└── StationWatchService (poll JSON mỗi 3 s)
```

**[Ảnh]** Sơ đồ khối hệ thống / ảnh bàn mạch thật.

---

## 3. Cảm biến và phần cứng

| Thành phần | Vai trò |
|------------|---------|
| Arduino Uno | Đọc cảm biến, LCD, còi, gửi UART |
| Wemos D1 Mini | Phân loại trạng thái, NTP/đồng hồ, Firebase |
| DHT11 | Nhiệt độ (°C), độ ẩm (%) |
| LDR | Độ tối 0–100 |
| Cảm biến mực nước | mm nước tích tụ |
| **BMP280** | **Áp suất không khí (hPa)** |
| LCD I2C 16×2 | Xoay trang: nhiệt, ẩm, sáng, nước, **áp suất** |
| Còi | Báo khi hạng cảnh báo ≥ 1 |

### Nối BMP280 (I2C, cùng LCD)

| BMP280 | Uno |
|--------|-----|
| VCC | 3.3V (hoặc 5V nếu module có regulator) |
| GND | GND |
| SDA | A4 |
| SCL | A5 |

Địa chỉ thường `0x76` / `0x77`. Thư viện: **Adafruit BMP280**.

**[Ảnh]** Ảnh nối dây BMP280 trên breadboard.

---

## 4. Giao thức dữ liệu

### 4.1. UART Uno → Wemos
```
T:26.5|H:60|L:20|W:0|M:0.0|P:1008.25|F:0|N:42|X:A3
```
Checksum: XOR toàn bộ phần thân trước `|X:`.

Cờ lỗi `F`: bit `0x10` = lỗi áp suất.

### 4.2. Firebase `/current_weather` (bổ sung cuối kỳ)
- `pressure` (hPa), `pressure_error` (bool)
- `pressure_delta` (hPa): hiện tại − mẫu cũ trên Wemos (≥ 30 s)
- Các trường cũ: temperature, humidity, light, water, status, title, message, alert_rank, sun_alert, sampled_at, …

---

## 5. Thuật toán phân loại (Wemos)

Xét từ trên xuống:

1. Nước ≥ 25 mm → **ngập** (rank 3)
2. 1 mm < nước < 25 → **đang mưa** (rank 2)
3. Nước ≤ 1 mm → **sắp mưa** (rank 1):
   - BMP ổn: ẩm ≥ 80% và `pressure_delta` ≤ −1.5 hPa
   - BMP lỗi: dự phòng ẩm ≥ 85% + tối ≥ 75% + đang tối thêm (tránh nhầm đêm/sương khi có khí áp)
4. Nước ≤ 1 và tối ≥ 60 → nhiều mây
5. Nước ≤ 1, tối < 60, ẩm < 80 → nắng
6. Còn lại → đang theo dõi

**Ý nghĩa khoa học ngắn:** áp suất giảm thường đi kèm hệ thống thời tiết xấu đến gần; kết hợp độ ẩm giúp giảm báo giả khi chỉ tối/ẩm ban đêm mà áp suất ổn.

Nắng gắt: nhiệt ≥ 35°C, tối < 60, nước ≤ 1 → `sun_alert`.

Chi tiết ngưỡng: `thuat-toan-du-bao.txt`.

---

## 6. Ứng dụng Flutter / Android

- Banner trạng thái lấy từ firmware (`title`, `message`, `status`)
- Năm ô số đo: nhiệt (lớn), ẩm, ánh sáng, mực nước, **áp suất + dòng xu hướng ΔP**
- Công tắc thông báo
- Cảnh báo: mưa/ngập/sắp mưa, nắng gắt, **áp suất giảm nhanh**
- Nền: `StationWatchService` poll JSON, full-screen khi cần

**[Ảnh]** Màn hình app có ô áp suất / thông báo áp suất giảm.

---

## 7. Lắp ráp và hiệu chỉnh

1. Cắm BMP280 đúng chân I2C; Serial Uno in `BMP280: OK`.
2. LCD xoay tới trang “Ap suat” — thấy số hPa (khoảng 990–1020 tùy nơi).
3. Firebase có `pressure` và `pressure_delta`.
4. Demo ΔP: để trạm chạy ≥ 30–60 giây rồi (nếu cần) mô tả ngưỡng −1.5 hPa; khi ẩm cao + ΔP đủ âm → banner “sắp mưa” trước khi ướt que nước.

---

## 8. Kết quả và hạn chế

### Đạt được
- Thêm kênh quan trắc áp suất end-to-end (Uno → Wemos → Firebase → App).
- Cải thiện phát hiện sắp mưa nhờ xu hướng áp suất.
- Bổ sung cảnh báo và hiển thị phục vụ demo cuối kỳ.

### Hạn chế
- Dùng **ΔP tương đối**, không hiệu chỉnh QNH theo độ cao địa phương.
- Buffer xu hướng trên ESP8266 có giới hạn mẫu; cửa sổ thời gian phụ thuộc chu kỳ ~2 s/mẫu.
- DHT11 độ phân giải thô; cảm biến nước chỉ phản ánh nước tại que đo.

### Hướng phát triển
- Lưu lịch sử dài hơn trên Firebase `/history` để vẽ biểu đồ áp suất.
- Hiệu chỉnh độ cao / so sánh với trạm chuẩn gần nhất.

---

## 9. Kết luận

Giữ nguyên nền tảng giữa kỳ đã ổn định, cuối kỳ bổ sung BMP280 và logic áp suất giúp trạm **nhiều tính năng hơn** và **báo sắp mưa sớm hơn**, phù hợp yêu cầu nâng điểm sản phẩm.

---

## Phụ lục

- A. Mã nguồn: `firmware/uno/uno.ino`, `firmware/wemos/wemos.ino`, `lib/`
- B. Kịch bản demo: `huong-dan-demo-cuoi-ky.md`
- C. **[Ảnh]** Sơ đồ chân / ảnh sản phẩm / ảnh app
