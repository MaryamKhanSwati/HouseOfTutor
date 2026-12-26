import 'package:flutter_test/flutter_test.dart';
import 'package:house_of_tutor/AdminSubject.dart';
import 'package:house_of_tutor/services/fee_range_helper.dart';

void main() {
  test('formatFee keeps decimals', () {
    expect(formatFee(950), '950');
    expect(formatFee(950.5), '950.50');
    expect(formatFee(1200.75), '1200.75');
  });

  test('Subject keeps Visiting and Non-Visiting fees apart', () {
    final subject = Subject.fromJson({
      'id': 5,
      'courseTitle': 'Sqa',
      'minRate': 700,
      'maxRate': 1000,
      'visitingMinRate': 1000,
      'visitingMaxRate': 1400,
      'nonVisitingMinRate': 700,
      'nonVisitingMaxRate': 1000,
      'courseCodes': [],
    });

    expect(subject.visitingMinRate, 1000);
    expect(subject.visitingMaxRate, 1400);
    expect(subject.nonVisitingMinRate, 700);
    expect(subject.nonVisitingMaxRate, 1000);
  });
}
