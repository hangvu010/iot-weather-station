class StationNotice {
  const StationNotice({required this.title, required this.body});

  final String title;
  final String body;
}

const double kHarshSunCelsius = 35;

/// [light] is the station darkness reading: 0 is brightest, 100 is darkest.
StationNotice? harshSunNotice({
  required double temperature,
  required int light,
  required int water,
}) {
  final bright = light < 60;
  final dry = water <= 1;
  if (temperature < kHarshSunCelsius || !bright || !dry) {
    return null;
  }
  return StationNotice(
    title: 'TRỜI QUÁ NẮNG',
    body:
        'Nhiệt độ ${temperature.toStringAsFixed(1)}°C và trời đang nắng gắt. '
        'Mặc áo chống nắng, đội nón và uống nhiều nước.',
  );
}

StationNotice morningBrief({
  required double temperature,
  required int humidity,
  required int light,
  required int water,
  required String nowcastTitle,
}) {
  final brightness = (100 - light).clamp(0, 100);
  final sun = harshSunNotice(
    temperature: temperature,
    light: light,
    water: water,
  );
  final advice = sun == null ? '' : ' ${sun.body}';
  return StationNotice(
    title: 'Bản tin 7 giờ tại trạm',
    body:
        '$nowcastTitle. Nhiệt độ ${temperature.toStringAsFixed(1)}°C, '
        'ẩm $humidity%, mưa $water mm, ánh sáng $brightness%.$advice',
  );
}

DateTime nextMorningAtSeven(DateTime now) {
  final local = now.toLocal();
  var scheduled = DateTime(local.year, local.month, local.day, 7);
  if (!scheduled.isAfter(local)) {
    scheduled = scheduled.add(const Duration(days: 1));
  }
  return scheduled;
}
