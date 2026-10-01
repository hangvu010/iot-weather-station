import 'package:flutter_test/flutter_test.dart';
import 'package:weather_nowcasting/fuzzy_nowcast.dart';
import 'package:weather_nowcasting/indices.dart';
import 'package:weather_nowcasting/smoothing.dart';
import 'package:weather_nowcasting/station_notices.dart';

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

  test('harsh sun needs heat, a bright sky, and almost no water', () {
    final notice = harshSunNotice(temperature: 36, light: 20, water: 0);
    expect(notice, isNotNull);
    expect(notice!.title, 'TRỜI QUÁ NẮNG');
    expect(notice.body, contains('uống nhiều nước'));
    expect(notice.body, contains('Mặc áo'));
    expect(harshSunNotice(temperature: 36, light: 70, water: 0), isNull);
    expect(harshSunNotice(temperature: 30, light: 20, water: 0), isNull);
    expect(harshSunNotice(temperature: 36, light: 20, water: 5), isNull);
  });

  test(
    'the morning brief is the next 7:00 and includes the station reading',
    () {
      expect(
        nextMorningAtSeven(DateTime(2026, 10, 1, 6, 30)),
        DateTime(2026, 10, 1, 7),
      );
      expect(
        nextMorningAtSeven(DateTime(2026, 10, 1, 7)),
        DateTime(2026, 10, 2, 7),
      );
      final brief = morningBrief(
        temperature: 36,
        humidity: 50,
        light: 20,
        water: 0,
        nowcastTitle: 'TRỜI NẮNG RÁO',
      );
      expect(brief.title, 'Bản tin 7 giờ tại trạm');
      expect(brief.body, contains('36.0°C'));
      expect(brief.body, contains('ánh sáng 80%'));
      expect(brief.body, contains('uống nhiều nước'));
    },
  );
}
