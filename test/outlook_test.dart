import 'package:flutter_test/flutter_test.dart';
import 'package:weather_nowcasting/forecast_ledger.dart';
import 'package:weather_nowcasting/nowcast.dart';
import 'package:weather_nowcasting/outlook.dart';

void main() {
  final clock = DateTime(2026, 9, 28, 17);

  StationOutlook look({
    double temperature = 30,
    int humidity = 50,
    int light = 20,
    int water = 0,
    List<TrendSample> samples = const [],
  }) {
    return buildOutlook(
      temperature: temperature,
      humidity: humidity,
      light: light,
      water: water,
      samples: samples,
      now: clock,
    );
  }

  test('sunny station stays clear across the hour', () {
    final outlook = look(humidity: 51, light: 40, water: 0, temperature: 32);
    expect(outlook.slots.map((slot) => slot.minutesAhead), [0, 15, 30, 60]);
    expect(outlook.slots.map((slot) => slot.label), [
      'Bây giờ',
      '17:15',
      '17:30',
      '18:00',
    ]);
    expect(
      outlook.slots.every((slot) => slot.nowcast.state == WeatherState.sunny),
      isTrue,
    );
    expect(outlook.now.rainChance, lessThan(30));
    expect(outlook.narrative, contains('nắng ráo'));
  });

  test('stagnant humid overcast does not invent rain within 15 minutes', () {
    final outlook = look(humidity: 80, light: 65, water: 0);
    expect(outlook.now.nowcast.state, WeatherState.overcast);
    expect(
      outlook.slots.every(
        (slot) => slot.nowcast.state == WeatherState.overcast,
      ),
      isTrue,
    );
    expect(
      outlook.slots.every((slot) => slot.rainChance == outlook.now.rainChance),
      isTrue,
    );
    expect(
      planRainAlert(
        outlook: outlook,
        previousRank: 0,
        enabled: true,
      ).shouldNotify,
      isFalse,
    );
  });

  test('pre-rain without a rising trend stays pre-rain', () {
    final outlook = look(humidity: 88, light: 80, water: 0);
    expect(outlook.now.nowcast.state, WeatherState.preRain);
    final soon = outlook.slots.firstWhere((slot) => slot.minutesAhead == 15);
    expect(soon.nowcast.state, WeatherState.preRain);
    expect(soon.rainChance, outlook.now.rainChance);
  });

  test('humidity and darkness rising for 10 minutes reach pre-rain in 15', () {
    final outlook = look(
      humidity: 80,
      light: 68,
      water: 0,
      samples: [
        TrendSample(
          at: clock.subtract(const Duration(minutes: 10)),
          humidity: 74,
          light: 60,
          water: 0,
        ),
        TrendSample(at: clock, humidity: 80, light: 68, water: 0),
      ],
    );
    expect(outlook.now.nowcast.state, WeatherState.overcast);
    expect(
      outlook.slots.firstWhere((slot) => slot.minutesAhead == 15).nowcast.state,
      WeatherState.preRain,
    );
    expect(outlook.narrative, contains('15 phút'));
  });

  test('a one millimetre water rise reaches rain within 15 minutes', () {
    final outlook = look(
      humidity: 50,
      light: 20,
      water: 1,
      samples: [
        TrendSample(
          at: clock.subtract(const Duration(minutes: 10)),
          humidity: 50,
          light: 20,
          water: 0,
        ),
        TrendSample(at: clock, humidity: 50, light: 20, water: 1),
      ],
    );
    expect(
      outlook.slots.firstWhere((slot) => slot.minutesAhead == 15).nowcast.state,
      WeatherState.raining,
    );
  });

  test('humidity rising alone does not raise the 15 minute rain chance', () {
    final outlook = look(
      humidity: 80,
      light: 65,
      water: 0,
      samples: [
        TrendSample(
          at: clock.subtract(const Duration(minutes: 10)),
          humidity: 70,
          light: 65,
          water: 0,
        ),
        TrendSample(at: clock, humidity: 80, light: 65, water: 0),
      ],
    );
    final soon = outlook.slots.firstWhere((slot) => slot.minutesAhead == 15);
    expect(soon.nowcast.state, WeatherState.overcast);
    expect(soon.rainChance, lessThanOrEqualTo(outlook.now.rainChance));
  });

  test('alert fires once when the measured trend expects rain, then again only if it worsens', () {
    final outlook = look(
      humidity: 80,
      light: 68,
      water: 0,
      samples: [
        TrendSample(
          at: clock.subtract(const Duration(minutes: 10)),
          humidity: 74,
          light: 60,
          water: 0,
        ),
        TrendSample(at: clock, humidity: 80, light: 68, water: 0),
      ],
    );
    final first = planRainAlert(
      outlook: outlook,
      previousRank: 0,
      enabled: true,
    );
    expect(first.shouldNotify, isTrue);
    expect(first.title, contains('Sắp có mưa'));
    expect(first.body, contains('15 phút'));

    final repeat = planRainAlert(
      outlook: outlook,
      previousRank: first.nextRank,
      enabled: true,
    );
    expect(repeat.shouldNotify, isFalse);

    final flood = look(water: 30, humidity: 90, light: 80);
    final worse = planRainAlert(
      outlook: flood,
      previousRank: first.nextRank,
      enabled: true,
    );
    expect(worse.shouldNotify, isTrue);
    expect(worse.title, 'CẢNH BÁO NGẬP LỤT!');
  });

  test('alerts stay quiet while the switch is off or the sky is clear', () {
    final clear = look(humidity: 40, light: 20, water: 0);
    expect(
      planRainAlert(
        outlook: clear,
        previousRank: 0,
        enabled: true,
      ).shouldNotify,
      isFalse,
    );
    final stormy = look(humidity: 90, light: 80, water: 0);
    expect(
      planRainAlert(
        outlook: stormy,
        previousRank: 0,
        enabled: false,
      ).shouldNotify,
      isFalse,
    );
  });

  test('a measured darkening trend is described', () {
    final start = DateTime(2026, 9, 28, 17);
    final outlook = look(
      humidity: 70,
      light: 70,
      samples: [
        TrendSample(at: start, humidity: 60, light: 50, water: 0),
        TrendSample(
          at: start.add(const Duration(minutes: 10)),
          humidity: 70,
          light: 70,
          water: 0,
        ),
      ],
    );
    expect(outlook.trendReady, isTrue);
    expect(outlook.signals, contains('Độ ẩm đang tăng'));
    expect(outlook.signals, contains('Trời đang tối dần'));
  });

  test('a forecast is scored against the water measured 15 minutes later', () {
    final issued = DateTime(2026, 9, 28, 17);
    final open = ForecastLedger.empty.consider(
      at: issued,
      water: 0,
      expectedRain: false,
    );
    final waiting = open.consider(
      at: issued.add(const Duration(minutes: 10)),
      water: 0,
      expectedRain: true,
    );
    expect(waiting.verdicts, isEmpty);
    expect(waiting.pending!.at, issued);

    final missed = open.consider(
      at: issued.add(const Duration(minutes: 15)),
      water: 2,
      expectedRain: true,
    );
    expect(missed.verdicts.single.expectedRain, isFalse);
    expect(missed.verdicts.single.actualRain, isTrue);
    expect(missed.verdicts.single.matched, isFalse);
    expect(missed.scoreLine, contains('0/1'));

    final hit = missed.consider(
      at: issued.add(const Duration(minutes: 30)),
      water: 3,
      expectedRain: true,
    );
    expect(hit.hits, 1);
    expect(hit.scoreLine, contains('1/2'));
  });
}
