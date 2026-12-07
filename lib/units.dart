/// Weights are always stored in kilograms; a profile's unit only decides how
/// they are shown and typed.
enum WeightUnit {
  kg(kilograms: 1, decimals: 2, defaultStep: 2.5),
  lb(kilograms: 0.45359237, decimals: 1, defaultStep: 5);

  const WeightUnit({
    required this.kilograms,
    required this.decimals,
    required this.defaultStep,
  });

  /// Weight of one unit in kilograms.
  final double kilograms;

  /// Most decimals shown for this unit.
  final int decimals;

  /// Suggested weight increase and decrease for a new rule.
  final double defaultStep;

  String get label => name;

  WeightUnit get other => this == kg ? lb : kg;

  static WeightUnit parse(String? value) => value == lb.name ? lb : kg;

  /// The value shown to the user for a stored weight.
  double fromKg(double weight) => _round(weight / kilograms, decimals);

  /// The stored weight (two decimals) for a value the user typed.
  double toKg(double value) => _round(value * kilograms, 2);

  String format(double weightKg) => formatNumber(fromKg(weightKg));

  String formatWithUnit(double weightKg) => '${format(weightKg)} $label';
}

double _round(double value, int decimals) =>
    double.parse(value.toStringAsFixed(decimals));

/// "36" instead of "36.0", otherwise the number as it is.
String formatNumber(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

/// Accepts both "36.5" and "36,5".
double? parseNumber(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value != null && value.isFinite ? value : null;
}
