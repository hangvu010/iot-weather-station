import 'package:flutter_test/flutter_test.dart';
import 'package:weather_nowcasting/main.dart';

void main() {
  NowcastResult cast({
    double temperature = 30,
    int humidity = 50,
    int light = 20,
    int water = 0,
  }) {
    return evaluateNowcasting(
      temperature: temperature,
      humidity: humidity,
      light: light,
      water: water,
    );
  }

  test('flood warning at the 25 mm threshold', () {
    final result = cast(water: 25, humidity: 10, light: 0);
    expect(result.state, WeatherState.flood);
    expect(result.severity, AlertSeverity.danger);
    expect(result.title, 'CẢNH BÁO NGẬP LỤT!');
    expect(
      result.message,
      'Mực nước đo được đạt mức nguy hiểm. Đề phòng ngập úng đồ đạc.',
    );
  });

  test('rain sits strictly between 1 mm and 25 mm', () {
    final result = cast(water: 2);
    expect(result.state, WeatherState.raining);
    expect(result.severity, AlertSeverity.warning);
    expect(result.title, 'TRỜI ĐANG CÓ MƯA');
    expect(cast(water: 24).state, WeatherState.raining);
    expect(
      cast(water: 1, humidity: 50, light: 10).state,
      isNot(WeatherState.raining),
    );
  });

  test(
    'pre-rain needs standing water at or below 1 mm, humidity and darkness',
    () {
      final result = cast(water: 1, humidity: 85, light: 75);
      expect(result.state, WeatherState.preRain);
      expect(result.severity, AlertSeverity.alert);
      expect(result.title, 'CẢNH BÁO SẮP CÓ MƯA DÔNG');
      expect(
        cast(water: 0, humidity: 84, light: 90).state,
        WeatherState.monitoring,
      );
    },
  );

  test('overcast covers darkness from 60 up to but not including 75', () {
    final result = cast(water: 0, humidity: 90, light: 60);
    expect(result.state, WeatherState.overcast);
    expect(result.severity, AlertSeverity.info);
    expect(result.title, 'TRỜI NHIỀU MÂY / ÂM U');
    expect(
      cast(water: 0, light: 74, humidity: 40).state,
      WeatherState.overcast,
    );
  });

  test('sunny requires a bright, drier sky and almost no water', () {
    final result = cast(water: 0, humidity: 79, light: 59, temperature: 32);
    expect(result.state, WeatherState.sunny);
    expect(result.severity, AlertSeverity.success);
    expect(result.title, 'TRỜI NẮNG RÁO');
    expect(result.message, 'Thời tiết thuận lợi cho các hoạt động ngoài trời.');
    expect(
      cast(water: 0, humidity: 80, light: 59).state,
      WeatherState.monitoring,
    );
  });

  test('flood outranks heat, and heat is attached as a climate note', () {
    final result = cast(water: 40, temperature: 36);
    expect(result.state, WeatherState.flood);
    expect(result.climateNote, contains('oi bức'));
    expect(
      cast(temperature: 18, water: 0, humidity: 40, light: 10).climateNote,
      contains('hơi thấp'),
    );
    expect(cast(temperature: 28).climateNote, isNull);
  });

  test('parser accepts the live Firebase map', () {
    final reading = WeatherReading.parse({
      'humidity': 51,
      'light': 58,
      'temperature': 36,
      'water': 0,
    });
    expect(reading.temperature, 36);
    expect(reading.humidity, 51);
    expect(reading.light, 58);
    expect(reading.water, 0);

    final nowcast = evaluateNowcasting(
      temperature: reading.temperature,
      humidity: reading.humidity,
      light: reading.light,
      water: reading.water,
    );
    expect(nowcast.state, WeatherState.sunny);
  });
}
