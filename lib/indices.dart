import 'dart:math' as math;

/// Magnus formula over water. Returns dew point in °C.
double dewPointCelsius(double temperatureC, int relativeHumidity) {
  final rh = relativeHumidity.clamp(1, 100) / 100.0;
  const a = 17.625;
  const b = 243.04;
  final gamma = math.log(rh) + (a * temperatureC) / (b + temperatureC);
  return (b * gamma) / (a - gamma);
}

/// Rothfusz heat index. Below 27°C the formula is outside its range,
/// so the reading itself is returned.
double heatIndexCelsius(double temperatureC, int relativeHumidity) {
  if (temperatureC < 27) {
    return temperatureC;
  }
  final t = temperatureC * 9 / 5 + 32;
  final r = relativeHumidity.clamp(0, 100).toDouble();
  var hi =
      -42.379 +
      2.04901523 * t +
      10.14333127 * r -
      0.22475541 * t * r -
      0.00683783 * t * t -
      0.05481717 * r * r +
      0.00122874 * t * t * r +
      0.00085282 * t * r * r -
      0.00000199 * t * t * r * r;
  if (r < 13 && t >= 80 && t <= 112) {
    hi -= ((13 - r) / 4) * math.sqrt((17 - (t - 95).abs()) / 17);
  } else if (r > 85 && t >= 80 && t <= 87) {
    hi += ((r - 85) / 10) * ((87 - t) / 5);
  }
  return (hi - 32) * 5 / 9;
}
