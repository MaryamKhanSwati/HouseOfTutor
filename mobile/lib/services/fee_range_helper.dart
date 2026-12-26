/// Shared Visiting / Non-Visiting fee-range logic for the Flutter app.
///
/// This mirrors `FeeRangeHelper.cs` in the ASP.NET Core API exactly:
///   * `Tutor.teaching_mode` is already stored as `Visiting` /
///     `Non-Visiting` backend-side, so this file only normalises case /
///     separators coming from JSON.
///   * The applicable range for a tutor is their type pair, falling back
///     to the legacy (common) pair when the type pair is not configured —
///     which is the pre-migration state of every existing subject.
///   * Admin validation: every pair is complete, > 0, min <= max, and the
///     Visiting range must be HIGHER than the Non-Visiting range
///     (visitingMin >= nonVisitingMin, visitingMax >= nonVisitingMax, and
///     at least one bound strictly greater).
///
/// Pure Dart (no Flutter imports) so it can be unit-tested directly —
/// see `test/fee_range_helper_test.dart`.
library;

/// A resolved admin fee range. [isConfigured] is false when min/max are 0.
class FeeRange {
  final double min;
  final double max;

  const FeeRange(this.min, this.max);

  bool get isConfigured => min > 0 && max >= min;

  @override
  bool operator ==(Object other) =>
      other is FeeRange && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(min, max);

  @override
  String toString() => 'FeeRange($min, $max)';
}

/// Normalises any incoming teaching-mode value to `Visiting`,
/// `Non-Visiting`, or `''` (unknown / not provided).
String normalizeTeachingMode(dynamic value) {
  final text = value
      ?.toString()
      .trim()
      .toLowerCase()
      .replaceAll('_', '-')
      .replaceAll(RegExp(r'\s+'), '');

  if (text == null || text.isEmpty) return '';
  if (text == 'visiting') return 'Visiting';
  if (text == 'non-visiting' || text == 'nonvisiting') return 'Non-Visiting';
  return '';
}

bool isVisitingMode(String? teachingMode) =>
    normalizeTeachingMode(teachingMode) == 'Visiting';

bool isNonVisitingMode(String? teachingMode) =>
    normalizeTeachingMode(teachingMode) == 'Non-Visiting';

/// Human label for messages, e.g. `Visiting`, `Non-Visiting`, or `Tutor`.
String teachingModeLabel(String? teachingMode) {
  final normalized = normalizeTeachingMode(teachingMode);
  return normalized.isEmpty ? 'Tutor' : normalized;
}

/// Picks the range a tutor of [teachingMode] must price within:
/// Visiting pair for Visiting tutors, Non-Visiting pair otherwise,
/// legacy pair whenever the type pair is not configured.
FeeRange resolveApplicableFeeRange({
  required String? teachingMode,
  required double legacyMin,
  required double legacyMax,
  required double visitingMin,
  required double visitingMax,
  required double nonVisitingMin,
  required double nonVisitingMax,
}) {
  final normalized = normalizeTeachingMode(teachingMode);

  if (normalized == 'Visiting' && visitingMin > 0 && visitingMax >= visitingMin) {
    return FeeRange(visitingMin, visitingMax);
  }

  if (normalized == 'Non-Visiting' &&
      nonVisitingMin > 0 &&
      nonVisitingMax >= nonVisitingMin) {
    return FeeRange(nonVisitingMin, nonVisitingMax);
  }

  // Legacy fallback (also covers unknown TeachingMode on old tutor rows).
  return FeeRange(legacyMin, legacyMax);
}

/// Validates admin-entered pairs. A null bound means "pair not supplied"
/// (allowed for partial updates). Returns an error message, or null.
///
/// Messages intentionally match the backend (`FeeRangeHelper.cs`) so the
/// user sees the same text whichever layer rejects the input.
String? validateAdminFeeRanges({
  double? legacyMin,
  double? legacyMax,
  double? visitingMin,
  double? visitingMax,
  double? nonVisitingMin,
  double? nonVisitingMax,
}) {
  final legacyError = _validatePair(
    legacyMin,
    legacyMax,
    'Both legacy minimum and maximum rates must be provided together.',
  );
  if (legacyError != null) return legacyError;

  final visitingError = _validatePair(
    visitingMin,
    visitingMax,
    'Both Visiting minimum and maximum rates must be provided together.',
  );
  if (visitingError != null) return visitingError;

  final nonVisitingError = _validatePair(
    nonVisitingMin,
    nonVisitingMax,
    'Both Non-Visiting minimum and maximum rates must be provided together.',
  );
  if (nonVisitingError != null) return nonVisitingError;

  if (visitingMin != null &&
      visitingMax != null &&
      nonVisitingMin != null &&
      nonVisitingMax != null) {
    final visitingHigher = visitingMin >= nonVisitingMin &&
        visitingMax >= nonVisitingMax &&
        (visitingMin > nonVisitingMin || visitingMax > nonVisitingMax);

    if (!visitingHigher) {
      return 'Visiting tutor fee range must be higher than the Non-Visiting tutor fee range.';
    }
  }

  return null;
}

String? _validatePair(double? min, double? max, String pairMessage) {
  if ((min == null) != (max == null)) return pairMessage;
  if (min == null || max == null) return null;
  if (min < 0 || max < 0) return 'Rates cannot be negative.';
  if (min <= 0 || max <= 0) return 'Rates must be greater than zero.';
  if (min > max) return 'Minimum rate cannot be greater than maximum rate.';
  return null;
}

/// 950 -> "950", 950.5 -> "950.50". Never rounds away the paisa.
String formatFee(double value) =>
    value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
