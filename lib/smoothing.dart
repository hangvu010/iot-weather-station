class HoltLine {
  const HoltLine({required this.level, required this.slopePerStep});

  final double level;
  final double slopePerStep;
}

/// Holt linear smoothing. [slopePerStep] is the change between samples,
/// not per minute.
HoltLine holtLinear(
  List<double> values, {
  double alpha = 0.45,
  double beta = 0.25,
}) {
  if (values.isEmpty) {
    return const HoltLine(level: 0, slopePerStep: 0);
  }
  var level = values.first;
  var slope = values.length > 1 ? values[1] - values[0] : 0.0;
  for (var i = 1; i < values.length; i++) {
    final previous = level;
    level = alpha * values[i] + (1 - alpha) * (level + slope);
    slope = beta * (level - previous) + (1 - beta) * slope;
  }
  return HoltLine(level: level, slopePerStep: slope);
}

double slopePerMinute({
  required double slopePerStep,
  required int steps,
  required double spanMinutes,
}) {
  if (steps <= 0 || spanMinutes <= 0) {
    return 0;
  }
  return slopePerStep * steps / spanMinutes;
}
