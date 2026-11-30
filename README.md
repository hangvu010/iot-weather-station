# Trạm thời tiết khôn

Hệ thống đo thời tiết tại chỗ: cảm biến trên **Arduino Uno**, phân loại trên **Wemos D1 Mini**, đồng bộ **Firebase**, màn hình trên **app Flutter (Android)**.

Chỉ dùng số đo tại trạm. Không gọi API dự báo vùng.

## Tổng quan

```
Cảm biến → Arduino Uno → UART → Wemos D1 Mini → Firebase → App Flutter
```

| Thành phần | Việc làm |
|---|---|
| DHT11, LDR, cảm biến nước, BMP280, LCD, còi | Đo nhiệt độ, ẩm, ánh sáng, mưa, áp suất; hiện LCD; kêu cảnh báo |
| Arduino Uno | Đọc cảm biến, gửi khung UART, hiện LCD |
| Wemos D1 Mini | Phân loại thời tiết, đẩy lên Firebase |
| Firebase `/current_weather` | Bản tin thời gian thực |
| App Flutter | Hiện số đo, lời khuyên, biểu đồ áp suất, lịch sử cảnh báo, thông báo |

**Trạng thái trạm:** nắng ráo, nhiều mây, sắp mưa, đang mưa, ngập, đang theo dõi.

**Sắp mưa** ưu tiên theo ẩm cao + áp suất giảm (BMP280). Khi BMP lỗi mới dùng đường ẩm + trời tối.

Chi tiết ngưỡng: [`thuat-toan-du-bao.txt`](thuat-toan-du-bao.txt).

## Cách sử dụng

### 1. Phần cứng

1. Nối cảm biến, LCD và BMP280 với Uno (BMP280 dùng chung bus I2C với LCD: SDA = A4, SCL = A5).
2. Nối UART Uno ↔ Wemos: Uno D8 ← Wemos TX, Uno D9 → Wemos RX (có mức điện áp phù hợp), baud **9600**.
3. Sao chép `firmware/wemos/secrets.h.example` thành `firmware/wemos/secrets.h`, điền WiFi và token Firebase. File `secrets.h` không lên git.
4. Nạp [`firmware/uno/uno.ino`](firmware/uno/uno.ino) lên Uno.
5. Nạp firmware Wemos lên D1 Mini.
6. Cấp nguồn. LCD có số đo, Serial Uno 9600 thấy `BMP280: OK` là ổn.

### 2. App trên máy tính

Cần [Flutter](https://docs.flutter.dev/get-started/install) và kết nối mạng (đọc Firebase).

```bash
git clone https://github.com/hangvu010/iot-weather-station.git
cd iot-weather-station
```

Tạo file cấu hình Firebase Android (không nằm trong git):

```bash
copy android\app\google-services.json.example android\app\google-services.json
```

Mở Firebase Console → Project settings → Your apps → tải `google-services.json` thật, thay file vừa copy. Package name phải là `com.example.weather_nowcasting`.

```bash
flutter pub get
flutter run
```

### 3. Cài APK điện thoại

```bash
flutter build apk --release
```

File cài: `build/app/outputs/flutter-apk/app-release.apk`

Trên điện thoại:

1. Cài APK, mở app, chờ chữ **Trực tuyến**.
2. Bật **Thông báo** và cho phép quyền.
3. Giữ app mở khi demo biểu đồ áp suất (mẫu ghi trên máy khi app đang lắng nghe Firebase).

### 4. Kiểm tra nhanh

| Việc | Kết quả mong đợi |
|---|---|
| Board có nguồn + WiFi | App hiện nhiệt độ, ẩm, ánh sáng, mưa, áp suất |
| Tưới nước cảm biến | Trạng thái chuyển sang đang mưa / ngập theo mực nước |
| Bật thông báo | Máy báo khi sắp mưa, mưa, ngập, nắng gắt hoặc áp suất giảm |

Chạy test:

```bash
flutter test
```

## Cấu trúc thư mục

```text
firmware/uno/     Firmware Arduino Uno
firmware/wemos/   Firmware Wemos (phân loại + Firebase)
lib/              App Flutter
android/          Dịch vụ nền Android
test/             Unit test
thuat-toan-du-bao.txt
```

## Bảo mật

- `android/app/google-services.json` và mật khẩu WiFi / token Firebase **không** đưa lên git.
- Dùng `google-services.json.example` và placeholder trong `firmware/wemos/wemos.ino`.
- Nếu từng lộ key lên kho công khai: vào [Google Cloud Console](https://console.cloud.google.com/apis/credentials) hạn chế hoặc xoay API key; đổi mật khẩu WiFi nếu cần; tạo lại Firebase database secret / rules.

## Lưu ý

- Trạm nowcast tại chỗ, không phải dự báo nhiều ngày cho cả thành phố.
- Áp suất dùng xu hướng tương đối, không chỉnh về mực nước biển.
- DHT11 thô; cảm biến nước chỉ biết nước chạm đầu đo.
- Demo trong phòng máy lạnh đôi khi khó thấy áp suất tụt: nên show số hPa sống, biểu đồ, lịch sử cảnh báo, và mưa bằng cách cho nước vào cảm biến.
