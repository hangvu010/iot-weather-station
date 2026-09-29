import 'dart:convert';

import 'package:http/http.dart' as http;

class RegionHour {
  const RegionHour({
    required this.time,
    required this.temperatureC,
    required this.precipChance,
    required this.summary,
  });

  final DateTime time;
  final double temperatureC;
  final int precipChance;
  final String summary;
}

class RegionForecast {
  const RegionForecast({
    required this.placeName,
    required this.hours,
    required this.source,
  });

  final String placeName;
  final List<RegionHour> hours;
  final String source;
}

const String kRegionPlaceName = 'Hà Nội';
const double kRegionLatitude = 21.0278;
const double kRegionLongitude = 105.8342;
const String kRegionSource = 'Open-Meteo';

Future<RegionForecast> fetchRegionForecast() async {
  final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
    'latitude': kRegionLatitude.toString(),
    'longitude': kRegionLongitude.toString(),
    'hourly': 'temperature_2m,precipitation_probability,weather_code',
    'forecast_hours': '24',
    'timezone': 'Asia/Bangkok',
  });
  final response = await http.get(uri).timeout(const Duration(seconds: 12));
  if (response.statusCode != 200) {
    throw RegionForecastException(
      'Open-Meteo trả về mã ${response.statusCode}.',
    );
  }
  final decoded = jsonDecode(response.body);
  return parseOpenMeteo(decoded, placeName: kRegionPlaceName);
}

RegionForecast parseOpenMeteo(Object? decoded, {required String placeName}) {
  if (decoded is! Map) {
    throw const RegionForecastException('Dữ liệu vùng không phải bản ghi.');
  }
  final hourly = decoded['hourly'];
  if (hourly is! Map) {
    throw const RegionForecastException('Thiếu chuỗi hourly.');
  }
  final times = hourly['time'];
  final temps = hourly['temperature_2m'];
  final chances = hourly['precipitation_probability'];
  final codes = hourly['weather_code'];
  if (times is! List || temps is! List || chances is! List || codes is! List) {
    throw const RegionForecastException('Chuỗi giờ bị thiếu cột.');
  }
  final count = [
    times.length,
    temps.length,
    chances.length,
    codes.length,
  ].reduce((a, b) => a < b ? a : b);
  final hours = <RegionHour>[];
  for (var i = 0; i < count; i += 3) {
    final time = DateTime.tryParse('${times[i]}');
    if (time == null) {
      continue;
    }
    final code = _asInt(codes[i]);
    hours.add(
      RegionHour(
        time: time,
        temperatureC: _asDouble(temps[i]),
        precipChance: _asInt(chances[i]).clamp(0, 100),
        summary: regionalSummary(code),
      ),
    );
  }
  if (hours.isEmpty) {
    throw const RegionForecastException('Không có mốc giờ vùng.');
  }
  return RegionForecast(
    placeName: placeName,
    hours: hours,
    source: kRegionSource,
  );
}

String regionalSummary(int code) {
  if (code == 0) {
    return 'Quang';
  }
  if (code <= 3) {
    return 'Mây';
  }
  if (code == 45 || code == 48) {
    return 'Sương';
  }
  if (code >= 51 && code <= 67) {
    return 'Mưa phùn';
  }
  if (code >= 71 && code <= 77) {
    return 'Mưa lạnh';
  }
  if (code >= 80 && code <= 82) {
    return 'Mưa rào';
  }
  if (code >= 95) {
    return 'Dông';
  }
  if (code >= 61) {
    return 'Mưa';
  }
  return 'Theo dõi';
}

class RegionForecastException implements Exception {
  const RegionForecastException(this.message);
  final String message;
  @override
  String toString() => message;
}

int _asInt(Object? value) =>
    value is num ? value.round() : int.tryParse('$value') ?? 0;

double _asDouble(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
