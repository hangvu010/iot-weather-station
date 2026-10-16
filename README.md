# Trạm thời tiết khôn

App chỉ hiện số đo và trạng thái trạm đã ghi ở `/current_weather`. Nắng, mưa, ngập, sắp mưa do firmware Wemos kết luận.

Năm số đo:

- `temperature`: nhiệt độ, °C
- `humidity`: độ ẩm, %
- `light`: độ tối. 0 là sáng nhất, 100 là tối đặc. Màn hình hiện chỉ số ánh sáng = 100 trừ giá trị này
- `water`: lượng mưa, mm
- `pressure`: áp suất không khí, hPa (BMP280). `pressure_delta` là độ lệch so với mẫu cũ trên Wemos (âm = đang giảm)

## Phần cứng BMP280

Nối trên **Arduino Uno**, cùng bus I2C với LCD:

| BMP280 | Uno        |
|--------|------------|
| VCC    | 3.3V (hoặc 5V nếu module có regulator) |
| GND    | GND        |
| SDA    | A4         |
| SCL    | A5         |

Địa chỉ I2C thường là `0x76` hoặc `0x77`. Trong Arduino IDE cần cài thư viện **Adafruit BMP280** (kéo theo Adafruit Unified Sensor / Adafruit BusIO nếu IDE yêu cầu).

Điều kiện mưa, nắng, áp suất giảm và các công thức ghi trong `thuat-toan-du-bao.txt`.

Chạy trên máy:

```
flutter pub get
flutter run
```

Cài điện thoại bằng file `build/app/outputs/flutter-apk/app-release.apk`.

Trên app còn có:
- Gợi ý thời tiết bằng lời (không hiện số ΔP thô)
- Biểu đồ áp suất ~2 giờ (lưu trên máy khi app nhận Firebase)
- Lịch sử cảnh báo ngắn; nếu “sắp mưa / áp suất giảm” rồi sau đó có mưa sẽ ghi **Đúng**

Báo cáo cuối kỳ: `bao-cao-cuoi-ky.md`. Kịch bản demo: `huong-dan-demo-cuoi-ky.md`.
