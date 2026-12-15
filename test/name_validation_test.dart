import 'package:flutter_test/flutter_test.dart';
import 'package:intirasolusi_app/core/utils/validators.dart';

void main() {
  group('Validators.validateName supports unique and titled names', () {
    test('accepts academic/religious titles, dots, commas, apostrophes, and hyphens', () {
      const validNames = [
        'Dr. H. Ahmad Fauzi, S.Kom., M.T.',
        'Ir. M. Budi-Santoso, S.E.',
        "Hj. Siti A'isyah, S.Pd.",
        'Prof. Dr. H. M. Yusuf, S.H., M.H.',
        'Al',
        'R.A. Kartini',
      ];

      for (final name in validNames) {
        expect(Validators.validateName(name), isNull, reason: 'Failed on: $name');
      }
    });

    test('rejects empty, single-char, or punctuation-only names', () {
      expect(Validators.validateName(''), isNotNull);
      expect(Validators.validateName('   '), isNotNull);
      expect(Validators.validateName('A'), isNotNull);
      expect(Validators.validateName('...'), isNotNull);
    });

    test('extractInitial skips leading punctuation and handles empty strings', () {
      expect(Validators.extractInitial("Dr. H. Ahmad"), 'D');
      expect(Validators.extractInitial("'Aisyah"), 'A');
      expect(Validators.extractInitial('...'), 'N');
      expect(Validators.extractInitial(''), 'N');
    });
  });
}
