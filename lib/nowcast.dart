import 'package:flutter/material.dart';

enum WeatherState { flood, raining, preRain, overcast, sunny, monitoring }

enum AlertSeverity { danger, warning, alert, info, success, neutral }

class NowcastResult {
  const NowcastResult({
    required this.state,
    required this.severity,
    required this.title,
    required this.message,
    required this.icon,
    this.climateNote,
  });

  final WeatherState state;
  final AlertSeverity severity;
  final String title;
  final String message;
  final IconData icon;
  final String? climateNote;

  NowcastResult withClimate(String? note) {
    if (note == null || note == climateNote) {
      return this;
    }
    return NowcastResult(
      state: state,
      severity: severity,
      title: title,
      message: message,
      icon: icon,
      climateNote: note,
    );
  }
}

class WeatherReading {
  const WeatherReading({
    required this.temperature,
    required this.humidity,
    required this.light,
    required this.water,
  });

  final double temperature;
  final int humidity;
  final int light;
  final int water;

  factory WeatherReading.parse(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'Nút current_weather không phải là một bản ghi hợp lệ.',
      );
    }
    final data = Map<Object?, Object?>.from(raw);
    return WeatherReading(
      temperature: _requireDouble(data['temperature'], 'temperature'),
      humidity: _requireInt(data['humidity'], 'humidity'),
      light: _requireInt(data['light'], 'light'),
      water: _requireInt(data['water'], 'water'),
    );
  }

  WeatherReading copyWith({int? humidity, int? light, int? water}) {
    return WeatherReading(
      temperature: temperature,
      humidity: humidity ?? this.humidity,
      light: light ?? this.light,
      water: water ?? this.water,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is WeatherReading &&
        other.temperature == temperature &&
        other.humidity == humidity &&
        other.light == light &&
        other.water == water;
  }

  @override
  int get hashCode => Object.hash(temperature, humidity, light, water);
}

double _requireDouble(Object? value, String field) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    if (parsed != null) {
      return parsed;
    }
  }
  throw FormatException('Thiếu hoặc sai kiểu dữ liệu tại "$field".');
}

int _requireInt(Object? value, String field) {
  return _requireDouble(value, field).round();
}

String? _climateNote(double temperature) {
  if (temperature >= 35) {
    return 'Nhiệt độ ${temperature.toStringAsFixed(1)}°C ở mức oi bức. '
        'Hạn chế đứng nắng lâu và uống đủ nước.';
  }
  if (temperature <= 18) {
    return 'Nhiệt độ ${temperature.toStringAsFixed(1)}°C hơi thấp. '
        'Nên mặc thêm áo khi ra ngoài.';
  }
  return null;
}

/// Real-time nowcast from the station schema.
///
/// Rules run from the most severe condition to the calmest: flood, rain,
/// pre-rain thunderstorm, overcast, then clear. Any reading that matches
/// none of those patterns stays in a monitoring state.
NowcastResult evaluateNowcasting({
  required double temperature,
  required int humidity,
  required int light,
  required int water,
}) {
  final NowcastResult base;
  if (water >= 25) {
    base = const NowcastResult(
      state: WeatherState.flood,
      severity: AlertSeverity.danger,
      title: 'CẢNH BÁO NGẬP LỤT!',
      message: 'Mực nước đo được đạt mức nguy hiểm. Đề phòng ngập úng đồ đạc.',
      icon: Icons.flood,
    );
  } else if (water > 1 && water < 25) {
    base = const NowcastResult(
      state: WeatherState.raining,
      severity: AlertSeverity.warning,
      title: 'TRỜI ĐANG CÓ MƯA',
      message:
          'Mực nước tích lũy đang tăng. Hãy mang theo áo mưa khi ra ngoài.',
      icon: Icons.thunderstorm_rounded,
    );
  } else if (water <= 1 && humidity >= 85 && light >= 75) {
    base = const NowcastResult(
      state: WeatherState.preRain,
      severity: AlertSeverity.alert,
      title: 'CẢNH BÁO SẮP CÓ MƯA DÔNG',
      message: 'Độ ẩm cao và mây đen che tối đột ngột. Khả năng mưa dông trong 15-30 phút tới!',
      icon: Icons.cloudy_snowing,
    );
  } else if (water <= 1 && light >= 60 && light < 75) {
    base = const NowcastResult(
      state: WeatherState.overcast,
      severity: AlertSeverity.info,
      title: 'TRỜI NHIỀU MÂY / ÂM U',
      message: 'Trời râm mát, bức xạ nhiệt thấp.',
      icon: Icons.cloud,
    );
  } else if (water <= 1 && light < 60 && humidity < 80) {
    base = const NowcastResult(
      state: WeatherState.sunny,
      severity: AlertSeverity.success,
      title: 'TRỜI NẮNG RÁO',
      message: 'Thời tiết thuận lợi cho các hoạt động ngoài trời.',
      icon: Icons.wb_sunny_rounded,
    );
  } else {
    base = const NowcastResult(
      state: WeatherState.monitoring,
      severity: AlertSeverity.neutral,
      title: 'ĐANG THEO DÕI THỜI TIẾT',
      message: 'Số liệu chưa khớp mẫu mưa đã biết. Trạm tiếp tục quan trắc theo thời gian thực.',
      icon: Icons.sensors,
    );
  }
  return base.withClimate(_climateNote(temperature));
}

int rainRank(WeatherState state) {
  return switch (state) {
    WeatherState.flood => 3,
    WeatherState.raining => 2,
    WeatherState.preRain => 1,
    _ => 0,
  };
}

String shortForecastLabel(WeatherState state) {
  return switch (state) {
    WeatherState.flood => 'Ngập lụt',
    WeatherState.raining => 'Có mưa',
    WeatherState.preRain => 'Sắp mưa',
    WeatherState.overcast => 'Nhiều mây',
    WeatherState.sunny => 'Nắng ráo',
    WeatherState.monitoring => 'Theo dõi',
  };
}
