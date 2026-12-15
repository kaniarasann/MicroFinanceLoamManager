/// Shared y-axis scaling for the app's charts.
library;

/// A "nice" y-axis step (1, 2, 2.5 or 5 × 10ⁿ rupees) so that four steps
/// cover [peakRupees]. At least ₹1,000 so an empty chart still has an axis.
double niceAxisStep(double peakRupees) {
  final raw = peakRupees / 4;
  var magnitude = 1000.0;
  while (magnitude * 10 <= raw) {
    magnitude *= 10;
  }
  for (final f in <double>[1, 2, 2.5, 5, 10]) {
    if (magnitude * f >= raw) return magnitude * f;
  }
  return magnitude * 10;
}
