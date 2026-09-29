import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:weather_nowcasting/outlook.dart';

class StationHistory {
  static const storageKey = 'station_trend_samples_v1';
  static const maxSamples = 48;
  static const maxAge = Duration(hours: 6);

  static Future<List<TrendSample>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const [];
    }
    final cutoff = DateTime.now().subtract(maxAge);
    final samples = <TrendSample>[];
    for (final item in decoded) {
      if (item is! Map) {
        continue;
      }
      final at = DateTime.tryParse('${item['at']}');
      if (at == null || at.isBefore(cutoff)) {
        continue;
      }
      samples.add(
        TrendSample(
          at: at,
          humidity: _asInt(item['h']),
          light: _asInt(item['l']),
          water: _asInt(item['w']),
        ),
      );
    }
    if (samples.length > maxSamples) {
      return samples.sublist(samples.length - maxSamples);
    }
    return samples;
  }

  static Future<void> save(List<TrendSample> samples) async {
    final prefs = await SharedPreferences.getInstance();
    final kept = samples.length > maxSamples
        ? samples.sublist(samples.length - maxSamples)
        : samples;
    final payload = [
      for (final sample in kept)
        {
          'at': sample.at.toUtc().toIso8601String(),
          'h': sample.humidity,
          'l': sample.light,
          'w': sample.water,
        },
    ];
    await prefs.setString(storageKey, jsonEncode(payload));
  }
}

int _asInt(Object? value) {
  if (value is num) {
    return value.round();
  }
  return int.tryParse('$value') ?? 0;
}
