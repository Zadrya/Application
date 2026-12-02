// SPDX-License-Identifier: GPL-3.0-or-later

/// Dose units and the only conversion the app makes: between masses
/// (docs/SPEC.md, UC-02; docs/adr/0016-dose-classification-and-units.md).
library;

/// A unit of mass the app converts between.
enum MassUnit {
  /// µg, written with the micro sign (U+00B5) or the Greek mu (U+03BC).
  microgram(1),

  /// mg.
  milligram(1000),

  /// g.
  gram(1000000);

  new(this.micrograms);

  /// How many micrograms one of this unit is.
  final int micrograms;

  /// The mass unit written as [units], or null when [units] is anything
  /// else. Units are compared as written: no trimming and no case folding,
  /// since "Mg" or "mg THC" are not milligrams.
  static MassUnit? parse(String units) => switch (units) {
    'µg' || 'μg' => microgram,
    'mg' => milligram,
    'g' => gram,
    _ => null,
  };
}

/// [amount] in the unit [from], expressed in the unit [to], or null when the
/// two units do not convert.
///
/// Identical units return [amount] as it is, whatever they are. Otherwise
/// both must be [MassUnit]s; there is no other implicit conversion. The
/// result is rounded to 15 significant digits, so that a decimal such as
/// 0.15 g lands on 150 mg and not a hair beside a dose boundary.
double? convertDose(double amount, {required String from, required String to}) {
  if (from == to) return amount;
  final source = MassUnit.parse(from);
  final target = MassUnit.parse(to);
  if (source == null || target == null) return null;
  if (source == target) return amount;
  final converted = amount * source.micrograms / target.micrograms;
  return double.parse(converted.toStringAsPrecision(15));
}
