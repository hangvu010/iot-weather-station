enum StationStatus { flood, raining, preRain, overcast, sunny, monitoring }

class StationReading {
  const StationReading({
    required this.temperature,
    required this.humidity,
    required this.darkness,
    required this.water,
    required this.pressure,
    required this.pressureDelta,
    required this.temperatureError,
    required this.humidityError,
    required this.lightError,
    required this.waterError,
    required this.pressureError,
    required this.status,
    required this.title,
    required this.message,
    required this.alertRank,
    required this.sunAlert,
    required this.sunTitle,
    required this.sunMessage,
    required this.sampledAt,
    this.seq = 0,
  });

  final double temperature;
  final int humidity;

  /// 0 là sáng nhất, 100 là tối nhất. Màn hình hiện 100 trừ số này.
  final int darkness;
  final int water;

  /// Áp suất không khí (hPa) từ BMP280.
  final double pressure;

  /// Độ lệch so với mẫu cũ trên firmware (hPa). Âm = đang giảm.
  final double pressureDelta;
  final bool temperatureError;
  final bool humidityError;
  final bool lightError;
  final bool waterError;
  final bool pressureError;
  final StationStatus? status;
  final String title;
  final String message;
  final int alertRank;
  final bool sunAlert;
  final String? sunTitle;
  final String? sunMessage;
  final DateTime? sampledAt;
  final int seq;

  int get brightness => (100 - darkness).clamp(0, 100);

  /// Áp suất đang giảm nhanh (ngưỡng khớp firmware).
  bool get pressureFalling =>
      !pressureError && pressureDelta <= -1.5;

  /// Nhãn ngắn cho người dùng phổ thông (không hiện số ΔP thô).
  String get pressureTrendLabel {
    if (pressureError) return 'Chưa đo được';
    if (pressureDelta <= -1.5) return 'Đang giảm mạnh';
    if (pressureDelta <= -0.5) return 'Đang giảm nhẹ';
    if (pressureDelta >= 1.5) return 'Đang tăng mạnh';
    if (pressureDelta >= 0.5) return 'Đang tăng nhẹ';
    return 'Ổn định';
  }

  String get pressureAdvice {
    if (pressureError) {
      return 'Cảm biến áp suất chưa sẵn sàng.';
    }
    if (pressureDelta <= -1.5) {
      return 'Áp suất giảm nhanh — trời có thể sắp mưa. Nên mang áo mưa khi ra ngoài.';
    }
    if (pressureDelta <= -0.5) {
      return 'Áp suất đang giảm — thời tiết có xu hướng xấu hơn, để ý mây và độ ẩm.';
    }
    if (pressureDelta >= 1.5) {
      return 'Áp suất tăng mạnh — trời đang trong đà đẹp hơn, ít khả năng mưa gần.';
    }
    if (pressureDelta >= 0.5) {
      return 'Áp suất đang tăng — thời tiết có xu hướng ổn định / nắng hơn.';
    }
    return 'Áp suất ổn định — chưa thấy dấu hiệu mưa từ khí áp.';
  }

  String get humidityLabel {
    if (humidityError) return '—';
    if (humidity >= 85) return 'Rất ẩm';
    if (humidity >= 70) return 'Ẩm';
    if (humidity >= 40) return 'Dễ chịu';
    return 'Khô';
  }

  String get lightLabel {
    if (lightError) return '—';
    if (brightness >= 70) return 'Sáng';
    if (brightness >= 40) return 'Râm';
    return 'Tối';
  }

  String get waterLabel {
    if (waterError) return '—';
    if (water >= 25) return 'Nguy hiểm';
    if (water > 1) return 'Đang mưa';
    return 'Khô';
  }

  factory StationReading.parse(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('current_weather không phải bản ghi.');
    }
    final data = Map<Object?, Object?>.from(raw);
    final temperatureError = data['temperature_error'] == true;
    final humidityError = data['humidity_error'] == true;
    final lightError = data['light_error'] == true;
    final waterError = data['water_error'] == true;
    final pressureError = data['pressure_error'] == true ||
        (data['pressure'] == null && data['pressure_error'] != false);
    return StationReading(
      temperature: _num(data['temperature'], allowMissing: temperatureError),
      humidity: _num(data['humidity'], allowMissing: humidityError).round(),
      darkness: _num(data['light'], allowMissing: lightError).round(),
      water: _num(data['water'], allowMissing: waterError).round(),
      pressure: _num(data['pressure'], allowMissing: pressureError),
      pressureDelta: _num(data['pressure_delta'], allowMissing: true),
      temperatureError: temperatureError,
      humidityError: humidityError,
      lightError: lightError,
      waterError: waterError,
      pressureError: pressureError,
      status: _status(data['status']),
      title: data['title'] is String
          ? data['title'] as String
          : 'Đang chờ trạm',
      message: data['message'] is String
          ? data['message'] as String
          : 'Trạm sẽ gửi trạng thái sau mẫu đo tiếp theo.',
      alertRank: data['alert_rank'] is num
          ? (data['alert_rank'] as num).round()
          : 0,
      sunAlert: data['sun_alert'] == true,
      sunTitle: data['sun_title'] is String
          ? data['sun_title'] as String
          : null,
      sunMessage: data['sun_message'] is String
          ? data['sun_message'] as String
          : null,
      sampledAt: _time(data),
      seq: data['seq'] is num ? (data['seq'] as num).round() : 0,
    );
  }
}

double _num(Object? value, {required bool allowMissing}) {
  if (value == null && allowMissing) return 0;
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    if (parsed != null) return parsed;
  }
  throw FormatException('Sai số đo: $value');
}

StationStatus? _status(Object? raw) {
  return switch (raw) {
    'flood' => StationStatus.flood,
    'raining' => StationStatus.raining,
    'pre_rain' => StationStatus.preRain,
    'overcast' => StationStatus.overcast,
    'sunny' => StationStatus.sunny,
    'monitoring' => StationStatus.monitoring,
    _ => null,
  };
}

DateTime? _time(Map<Object?, Object?> data) {
  final raw = data['sampled_at'];
  if (data['time_valid'] != true || raw is! num || raw < 1000000000) {
    return null;
  }
  return DateTime.fromMillisecondsSinceEpoch(raw.toInt() * 1000, isUtc: true);
}
