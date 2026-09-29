import 'dart:math' as math;

import 'package:weather_nowcasting/fuzzy_nowcast.dart';
import 'package:weather_nowcasting/indices.dart';
import 'package:weather_nowcasting/nowcast.dart';
import 'package:weather_nowcasting/smoothing.dart';

class TrendSample {
  const TrendSample({
    required this.at,
    required this.humidity,
    required this.light,
    required this.water,
  });

  final DateTime at;
  final int humidity;
  final int light;
  final int water;
}

class ForecastSlot {
  const ForecastSlot({
    required this.minutesAhead,
    required this.label,
    required this.rainChance,
    required this.nowcast,
    required this.dewPointC,
    required this.feelsLikeC,
  });

  final int minutesAhead;
  final String label;
  final int rainChance;
  final NowcastResult nowcast;
  final double dewPointC;
  final double feelsLikeC;
}

class StationOutlook {
  const StationOutlook({
    required this.slots,
    required this.signals,
    required this.narrative,
    required this.trendReady,
    required this.engineName,
    required this.dewPointC,
    required this.feelsLikeC,
  });

  final List<ForecastSlot> slots;
  final List<String> signals;
  final String narrative;
  final bool trendReady;
  final String engineName;
  final double dewPointC;
  final double feelsLikeC;

  ForecastSlot get now => slots.first;
}

class AlertPlan {
  const AlertPlan({
    required this.shouldNotify,
    required this.nextRank,
    required this.title,
    required this.body,
  });

  final bool shouldNotify;
  final int nextRank;
  final String title;
  final String body;
}

const List<int> kForecastMinutes = [0, 15, 30, 60];

StationOutlook buildOutlook({
  required double temperature,
  required int humidity,
  required int light,
  required int water,
  List<TrendSample> samples = const [],
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  final current = WeatherReading(
    temperature: temperature,
    humidity: humidity,
    light: light,
    water: water,
  );
  final trend = _trend(samples);
  final slots = [
    for (final minutes in kForecastMinutes)
      _slot(current: current, trend: trend, minutes: minutes, clock: clock),
  ];
  return StationOutlook(
    slots: slots,
    signals: _signals(trend),
    narrative: _narrative(slots),
    trendReady: trend.ready,
    engineName: trend.engineName,
    dewPointC: dewPointCelsius(temperature, humidity),
    feelsLikeC: heatIndexCelsius(temperature, humidity),
  );
}

AlertPlan planRainAlert({
  required StationOutlook outlook,
  required int previousRank,
  required bool enabled,
}) {
  final risk = _leadingRisk(outlook);
  final rank = risk == null ? 0 : rainRank(risk.nowcast.state);
  if (!enabled) {
    return AlertPlan(
      shouldNotify: false,
      nextRank: previousRank,
      title: '',
      body: '',
    );
  }
  if (rank <= previousRank || risk == null) {
    return AlertPlan(shouldNotify: false, nextRank: rank, title: '', body: '');
  }
  final when = risk.minutesAhead == 0
      ? risk.nowcast.title
      : 'Sắp có mưa • ${risk.label}';
  final body = risk.minutesAhead == 0
      ? risk.nowcast.message
      : 'Dự báo khoảng ${risk.minutesAhead} phút nữa. ${risk.nowcast.message}';
  return AlertPlan(shouldNotify: true, nextRank: rank, title: when, body: body);
}

int estimateRainChance({
  required int humidity,
  required int light,
  required int water,
  required WeatherState state,
}) {
  final fuzzy = fuzzyRainChance(humidity: humidity, light: light, water: water);
  if (state == WeatherState.flood || water >= 25) {
    return math.max(fuzzy, 99).clamp(0, 99);
  }
  if (state == WeatherState.raining || water > 1) {
    return math.max(fuzzy, 88).clamp(0, 99);
  }
  return fuzzy;
}

ForecastSlot? _leadingRisk(StationOutlook outlook) {
  for (final slot in outlook.slots) {
    if (slot.minutesAhead > 30) {
      continue;
    }
    if (rainRank(slot.nowcast.state) > 0) {
      return slot;
    }
  }
  return null;
}

class _Trend {
  const _Trend({
    required this.ready,
    required this.spanMinutes,
    required this.humidityPerMin,
    required this.lightPerMin,
    required this.waterPerMin,
    required this.engineName,
  });

  final bool ready;
  final double spanMinutes;
  final double humidityPerMin;
  final double lightPerMin;
  final double waterPerMin;
  final String engineName;

  static const idle = _Trend(
    ready: false,
    spanMinutes: 0,
    humidityPerMin: 0,
    lightPerMin: 0,
    waterPerMin: 0,
    engineName: 'Giữ nguyên',
  );

  bool get canUpgradeRain {
    if (!ready || spanMinutes < 10) {
      return false;
    }
    final skyClosing = humidityPerMin > 0 && lightPerMin > 0;
    final waterRising = waterPerMin * math.min(spanMinutes, 15) >= 1;
    return skyClosing || waterRising;
  }
}

_Trend _trend(List<TrendSample> samples) {
  if (samples.length < 2) {
    return _Trend.idle;
  }
  final first = samples.first;
  final last = samples.last;
  final minutes = last.at.difference(first.at).inSeconds / 60;
  if (minutes < 1 / 3) {
    return _Trend.idle;
  }
  if (samples.length >= 3) {
    return _holtTrend(samples, minutes);
  }
  double rate(num delta) => delta / minutes;
  return _Trend(
    ready: true,
    spanMinutes: minutes,
    humidityPerMin: rate(last.humidity - first.humidity).clamp(-2, 2),
    lightPerMin: rate(last.light - first.light).clamp(-3, 3),
    waterPerMin: rate(last.water - first.water).clamp(-1, 1),
    engineName: 'Hai điểm',
  );
}

_Trend _holtTrend(List<TrendSample> samples, double spanMinutes) {
  final steps = samples.length - 1;
  double perMinute(List<double> values) {
    final line = holtLinear(values);
    return slopePerMinute(
      slopePerStep: line.slopePerStep,
      steps: steps,
      spanMinutes: spanMinutes,
    );
  }

  return _Trend(
    ready: true,
    spanMinutes: spanMinutes,
    humidityPerMin: perMinute([
      for (final sample in samples) sample.humidity.toDouble(),
    ]).clamp(-2, 2),
    lightPerMin: perMinute([
      for (final sample in samples) sample.light.toDouble(),
    ]).clamp(-3, 3),
    waterPerMin: perMinute([
      for (final sample in samples) sample.water.toDouble(),
    ]).clamp(-1, 1),
    engineName: 'Holt',
  );
}

ForecastSlot _slot({
  required WeatherReading current,
  required _Trend trend,
  required int minutes,
  required DateTime clock,
}) {
  final projected = _project(current, trend, minutes);
  final nowcast = evaluateNowcasting(
    temperature: projected.temperature,
    humidity: projected.humidity,
    light: projected.light,
    water: projected.water,
  );
  final chance = estimateRainChance(
    humidity: projected.humidity,
    light: projected.light,
    water: projected.water,
    state: nowcast.state,
  );
  final currentNowcast = evaluateNowcasting(
    temperature: current.temperature,
    humidity: current.humidity,
    light: current.light,
    water: current.water,
  );
  final baseline = estimateRainChance(
    humidity: current.humidity,
    light: current.light,
    water: current.water,
    state: currentNowcast.state,
  );
  final published = minutes > 0 && !trend.canUpgradeRain && chance > baseline
      ? baseline
      : chance;
  return ForecastSlot(
    minutesAhead: minutes,
    label: _clockLabel(minutes, clock),
    rainChance: published,
    nowcast: nowcast,
    dewPointC: dewPointCelsius(projected.temperature, projected.humidity),
    feelsLikeC: heatIndexCelsius(projected.temperature, projected.humidity),
  );
}

WeatherReading _project(WeatherReading current, _Trend trend, int minutes) {
  if (minutes == 0 || !trend.ready || trend.spanMinutes < 10) {
    return current;
  }
  final projected = current.copyWith(
    humidity: (current.humidity + trend.humidityPerMin * minutes).round().clamp(
      0,
      100,
    ),
    light: (current.light + trend.lightPerMin * minutes).round().clamp(0, 100),
    water: (current.water + trend.waterPerMin * minutes).round().clamp(0, 80),
  );
  final currentRank = rainRank(
    evaluateNowcasting(
      temperature: current.temperature,
      humidity: current.humidity,
      light: current.light,
      water: current.water,
    ).state,
  );
  final projectedRank = rainRank(
    evaluateNowcasting(
      temperature: projected.temperature,
      humidity: projected.humidity,
      light: projected.light,
      water: projected.water,
    ).state,
  );
  if (projectedRank > currentRank && !trend.canUpgradeRain) {
    return current;
  }
  return projected;
}

String _clockLabel(int minutes, DateTime clock) {
  if (minutes == 0) {
    return 'Bây giờ';
  }
  final time = clock.add(Duration(minutes: minutes));
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

List<String> _signals(_Trend trend) {
  if (!trend.ready) {
    return const ['Đang học xu hướng cảm biến'];
  }
  final signals = <String>[];
  if (trend.humidityPerMin >= 0.5) {
    signals.add('Độ ẩm đang tăng');
  }
  if (trend.humidityPerMin <= -0.5) {
    signals.add('Độ ẩm đang giảm');
  }
  if (trend.lightPerMin >= 0.5) {
    signals.add('Trời đang tối dần');
  }
  if (trend.lightPerMin <= -0.5) {
    signals.add('Trời đang sáng dần');
  }
  if (trend.waterPerMin >= 0.2) {
    signals.add('Mực nước đang tăng');
  }
  if (signals.isEmpty) {
    signals.add('Tín hiệu ổn định');
  }
  return signals;
}

String _narrative(List<ForecastSlot> slots) {
  final now = slots.first;
  final soon = slots.firstWhere((slot) => slot.minutesAhead == 30);
  final nowState = now.nowcast.state;
  final soonState = soon.nowcast.state;
  for (final slot in slots) {
    if (slot.minutesAhead == 0 || slot.minutesAhead > 30) {
      continue;
    }
    if (rainRank(slot.nowcast.state) > rainRank(nowState)) {
      return 'Khoảng ${slot.minutesAhead} phút nữa điều kiện mưa xuất hiện nếu xu hướng hiện tại tiếp tục.';
    }
  }
  if (nowState == WeatherState.preRain) {
    return 'Điều kiện sắp mưa đang có tại trạm. Chưa có xu hướng mới thì 15 phút tới không tự kết luận đã mưa.';
  }
  if (nowState == WeatherState.raining) {
    return 'Mưa đang xảy ra tại trạm. 30 phút tới khả năng mưa khoảng ${soon.rainChance}%.';
  }
  if (nowState == WeatherState.flood) {
    return 'Mực nước đang ở mức nguy hiểm. Tiếp tục theo dõi ngập trong 1 giờ tới.';
  }
  if (nowState == WeatherState.sunny && soonState == WeatherState.sunny) {
    return 'Nowcast 1 giờ tới vẫn nắng ráo. Chưa thấy dấu hiệu mưa gần.';
  }
  if (nowState == WeatherState.overcast) {
    return 'Trời nhiều mây. Khả năng mưa lúc này ${now.rainChance}%, khoảng 30 phút nữa là ${soon.rainChance}%.';
  }
  return 'Trạm đang theo dõi. Khả năng mưa 30 phút tới là ${soon.rainChance}%.';
}
