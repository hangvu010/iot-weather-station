import 'package:flutter_test/flutter_test.dart';
import 'package:weather_nowcasting/reading.dart';

void main() {
  test('keeps light and water when DHT is marked broken', () {
    final reading = StationReading.parse({
      'temperature_error': true,
      'humidity_error': true,
      'light': 20,
      'water': 3,
      'light_error': false,
      'water_error': false,
      'pressure': 1008.2,
      'pressure_delta': -0.4,
      'pressure_error': false,
      'status': 'raining',
      'title': 'TRỜI ĐANG CÓ MƯA',
      'message': 'Mang áo mưa.',
      'alert_rank': 2,
      'time_valid': true,
      'sampled_at': 1700000000,
    });

    expect(reading.temperatureError, isTrue);
    expect(reading.humidityError, isTrue);
    expect(reading.brightness, 80);
    expect(reading.water, 3);
    expect(reading.pressure, 1008.2);
    expect(reading.pressureDelta, -0.4);
    expect(reading.pressureFalling, isFalse);
    expect(reading.status, StationStatus.raining);
    expect(reading.sampledAt, isNotNull);
  });

  test('marks pressure falling when delta is steep', () {
    final reading = StationReading.parse({
      'temperature': 28,
      'humidity': 82,
      'light': 50,
      'water': 0,
      'pressure': 1005.0,
      'pressure_delta': -1.8,
      'temperature_error': false,
      'humidity_error': false,
      'light_error': false,
      'water_error': false,
      'pressure_error': false,
      'status': 'pre_rain',
      'title': 'CẢNH BÁO SẮP CÓ MƯA DÔNG',
      'message': 'Áp suất giảm.',
      'alert_rank': 1,
    });

    expect(reading.pressureFalling, isTrue);
    expect(reading.pressureTrendLabel, 'Đang giảm mạnh');
    expect(reading.pressureAdvice, contains('áo mưa'));
    expect(reading.status, StationStatus.preRain);
  });

  test('allows missing pressure when pressure_error is set', () {
    final reading = StationReading.parse({
      'temperature': 26,
      'humidity': 55,
      'light': 10,
      'water': 0,
      'pressure_error': true,
      'temperature_error': false,
      'humidity_error': false,
      'light_error': false,
      'water_error': false,
      'status': 'sunny',
      'title': 'TRỜI NẮNG RÁO',
      'message': 'Ok',
      'alert_rank': 0,
    });

    expect(reading.pressureError, isTrue);
    expect(reading.pressure, 0);
  });
}
