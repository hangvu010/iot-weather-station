/// Mamdani-style rain score from humidity, darkness and water level.
///
/// Consequents are singletons. The result is a weighted average of the
/// rules that actually fire, on a 0-100 scale.
int fuzzyRainChance({
  required int humidity,
  required int light,
  required int water,
}) {
  final h = humidity.toDouble();
  final dark = light.toDouble();
  final wet = water.toDouble();

  final dryAir = _fall(h, 40, 60);
  final comfortable = _tri(h, 45, 65, 85);
  final humid = _tri(h, 70, 88, 100);
  final saturated = _rise(h, 85, 96);

  final clearSky = _fall(dark, 25, 50);
  final cloudy = _tri(dark, 40, 62, 85);
  final darkSky = _rise(dark, 70, 90);

  final dryGround = _fall(wet, 0.2, 2);
  final raining = _trap(wet, 1, 4, 24, 30);
  final flooding = _rise(wet, 20, 26);
  if (flooding >= 0.5) {
    return 99;
  }

  final rules = <(double, double)>[
    (raining, 93),
    (_and(saturated, darkSky), 84),
    (_and(humid, darkSky), 76),
    (_and(humid, cloudy), 60),
    (_and(cloudy, dryGround), 44),
    (_and(_and(clearSky, dryAir), dryGround), 12),
    (_and(_and(comfortable, clearSky), dryGround), 18),
  ];

  var weight = 0.0;
  var weighted = 0.0;
  for (final rule in rules) {
    final strength = rule.$1;
    if (strength <= 0) {
      continue;
    }
    weight += strength;
    weighted += strength * rule.$2;
  }
  if (weight == 0) {
    return 20;
  }
  return (weighted / weight).round().clamp(0, 99);
}

double _and(double a, double b) => a < b ? a : b;

double _rise(double x, double start, double full) {
  if (x <= start) {
    return 0;
  }
  if (x >= full) {
    return 1;
  }
  return (x - start) / (full - start);
}

double _fall(double x, double full, double end) {
  if (x <= full) {
    return 1;
  }
  if (x >= end) {
    return 0;
  }
  return (end - x) / (end - full);
}

double _tri(double x, double left, double peak, double right) {
  return _and(_rise(x, left, peak), _fall(x, peak, right));
}

double _trap(
  double x,
  double riseEnd,
  double highStart,
  double highEnd,
  double fallEnd,
) {
  return _and(_rise(x, riseEnd, highStart), _fall(x, highEnd, fallEnd));
}
