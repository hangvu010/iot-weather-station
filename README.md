# Trạm thời tiết khôn

App đọc số đo trạm trên Firebase, nút `/current_weather`, rồi dự báo ngay tại cảm biến.

Bốn số đo:

- `temperature`: nhiệt độ, °C
- `humidity`: độ ẩm, %
- `light`: độ tối. 0 là sáng nhất, 100 là tối đặc. Màn hình hiện chỉ số ánh sáng = 100 trừ giá trị này
- `water`: lượng mưa, mm

Chạy trên máy:

```
flutter pub get
flutter run
```

Cài điện thoại bằng file `build/app/outputs/flutter-apk/app-release.apk`.

Điều kiện mưa, nắng và các công thức ghi trong `thuat-toan-du-bao.txt`. Code nằm trong `lib/`.
