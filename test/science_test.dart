import 'package:flutter_test/flutter_test.dart';
import 'package:weather_nowcasting/fuzzy_nowcast.dart';
import 'package:weather_nowcasting/indices.dart';
import 'package:weather_nowcasting/region_forecast.dart';
import 'package:weather_nowcasting/smoothing.dart';

void main() {
  test('dew point sits below a warm humid reading', () {
    final dew = dewPointCelsius(36, 51);
    expect(dew, greaterThan(22));
    expect(dew, lessThan(28));
    expect(dew, lessThan(36));
  });

  test('heat index rises above air temperature in hot humid air', () {
    final feels = heatIndexCelsius(36, 70);
    expect(feels, greaterThan(36));
    expect(heatIndexCelsius(22, 80), 22);
  });

  test('fuzzy score stays low in bright dry air and high in flood water', () {
    expect(fuzzyRainChance(humidity: 51, light: 40, water: 0), lessThan(30));
    expect(fuzzyRainChance(humidity: 90, light: 85, water: 0), greaterThan(60));
    expect(
      fuzzyRainChance(humidity: 40, light: 10, water: 30),
      greaterThan(90),
    );
  });

  test('Holt slope follows a steady rise', () {
    final line = holtLinear([10, 12, 14, 16, 18]);
    expect(line.slopePerStep, greaterThan(0));
    final perMinute = slopePerMinute(
      slopePerStep: line.slopePerStep,
      steps: 4,
      spanMinutes: 20,
    );
    expect(perMinute, greaterThan(0));
  });

  test('Open-Meteo hours are sampled every three hours', () {
    final forecast = parseOpenMeteo({
      'hourly': {
        'time': [
          '2026-09-28T18:00',
          '2026-09-28T19:00',
          '2026-09-28T20:00',
          '2026-09-28T21:00',
        ],
        'temperature_2m': [31.2, 30.4, 29.0, 28.5],
        'precipitation_probability': [10, 20, 55, 80],
        'weather_code': [1, 2, 61, 95],
      },
    }, placeName: 'TP. Hồ Chí Minh');

    expect(forecast.placeName, 'TP. Hồ Chí Minh');
    expect(forecast.source, 'Open-Meteo');
    expect(forecast.hours, hasLength(2));
    expect(forecast.hours.first.summary, 'Mây');
    expect(forecast.hours.first.precipChance, 10);
    expect(forecast.hours.last.summary, 'Dông');
    expect(forecast.hours.last.time.hour, 21);
  });
}
