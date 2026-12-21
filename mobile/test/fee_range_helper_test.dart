import 'package:flutter_test/flutter_test.dart';
import 'package:house_of_tutor/services/fee_range_helper.dart';

void main() {
  group('normalizeTeachingMode', () {
    test('canonical backend values pass through', () {
      expect(normalizeTeachingMode('Visiting'), 'Visiting');
      expect(normalizeTeachingMode('Non-Visiting'), 'Non-Visiting');
    });

    test('case / separator variants are normalised', () {
      expect(normalizeTeachingMode('visiting'), 'Visiting');
      expect(normalizeTeachingMode('NON_VISITING'), 'Non-Visiting');
      expect(normalizeTeachingMode(' non visiting '), 'Non-Visiting');
      expect(normalizeTeachingMode(null), '');
      expect(normalizeTeachingMode(''), '');
      expect(normalizeTeachingMode('Online'), '');
    });
  });

  group('resolveApplicableFeeRange', () {
    FeeRange resolve(String? mode) => resolveApplicableFeeRange(
          teachingMode: mode,
          legacyMin: 500,
          legacyMax: 2500,
          visitingMin: 1000,
          visitingMax: 4000,
          nonVisitingMin: 500,
          nonVisitingMax: 2000,
        );

    test('Visiting tutor gets the Visiting range', () {
      expect(resolve('Visiting'), const FeeRange(1000, 4000));
    });

    test('Non-Visiting tutor gets the Non-Visiting range', () {
      expect(resolve('Non-Visiting'), const FeeRange(500, 2000));
    });

    test('unknown mode falls back to the legacy range', () {
      expect(resolve(null), const FeeRange(500, 2500));
      expect(resolve(''), const FeeRange(500, 2500));
    });

    test('missing type pair falls back to the legacy range', () {
      final range = resolveApplicableFeeRange(
        teachingMode: 'Visiting',
        legacyMin: 500,
        legacyMax: 2500,
        visitingMin: 0,
        visitingMax: 0,
        nonVisitingMin: 0,
        nonVisitingMax: 0,
      );
      expect(range, const FeeRange(500, 2500));
    });
  });

  group('validateAdminFeeRanges', () {
    test('valid differentiated ranges pass', () {
      expect(
        validateAdminFeeRanges(
          visitingMin: 1000,
          visitingMax: 4000,
          nonVisitingMin: 500,
          nonVisitingMax: 2000,
        ),
        isNull,
      );
    });

    test('Visiting lower than Non-Visiting is rejected', () {
      expect(
        validateAdminFeeRanges(
          visitingMin: 400,
          visitingMax: 1500,
          nonVisitingMin: 500,
          nonVisitingMax: 2000,
        ),
        contains('must be higher'),
      );
    });

    test('identical ranges are rejected', () {
      expect(
        validateAdminFeeRanges(
          visitingMin: 500,
          visitingMax: 2000,
          nonVisitingMin: 500,
          nonVisitingMax: 2000,
        ),
        contains('must be higher'),
      );
    });

    test('incomplete pair is rejected', () {
      expect(
        validateAdminFeeRanges(visitingMin: 1000),
        contains('Visiting minimum and maximum'),
      );
    });

    test('min greater than max is rejected', () {
      expect(
        validateAdminFeeRanges(visitingMin: 3000, visitingMax: 1000),
        contains('cannot be greater'),
      );
    });

    test('absent pairs (partial update) pass', () {
      expect(validateAdminFeeRanges(), isNull);
    });
  });
}
