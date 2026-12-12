// Tables 3.7 (Sign Up), 3.9 (Login), 3.14/3.15 (password rules), 3.28 (feedback).
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/utils/password_strength.dart';
import 'package:glance_app/core/utils/validators.dart';

void main() {
  group('Email (ECP)', () {
    test('valid registered-style email passes', () {
      expect(Validators.email('clinician01@gmail.com'), isNull);
      expect(Validators.email('  name.surname+x@hospital.org.pk '), isNull);
    });
    test('Sign Up TC5: "clinician01@" is rejected', () {
      expect(Validators.email('clinician01@'), isNotNull);
    });
    test('empty / malformed emails are rejected', () {
      for (final bad in ['', '   ', 'clinician', '@gmail.com', 'a@b', 'a b@c.com']) {
        expect(Validators.email(bad), isNotNull, reason: bad);
      }
    });
  });

  group('Strong password (spec note: 8+, upper, lower, digit, special)', () {
    test('Sign Up TC1 / Reset TC1 / Change TC1 strong passwords pass', () {
      for (final ok in ['Glance@2026', 'NewGlance@27', 'Glance@2027']) {
        expect(Validators.newPassword(ok), isNull, reason: ok);
        expect(PasswordStrength.check(ok).meetsMinimum, isTrue);
      }
    });
    test('Sign Up TC2 "abc123", Reset TC6 "abc12", Change TC2 "pass123" are weak', () {
      for (final weak in ['abc123', 'abc12', 'pass123']) {
        expect(Validators.newPassword(weak), isNotNull, reason: weak);
      }
    });
    test('each missing class makes the password weak', () {
      for (final weak in ['glance@2026', 'GLANCE@2026', 'Glance@abcd', 'Glance20266', 'Gl@2026']) {
        expect(Validators.newPassword(weak), isNotNull, reason: weak);
      }
    });
    test('empty password is rejected on signup and login', () {
      expect(Validators.newPassword(''), isNotNull);
      expect(Validators.requiredPassword(''), isNotNull);
      expect(Validators.requiredPassword(null), isNotNull);
    });
    test('strength indicator levels (FR-1.2)', () {
      expect(PasswordStrength.levelOf(''), PasswordStrengthLevel.empty);
      expect(PasswordStrength.levelOf('abc'), PasswordStrengthLevel.weak);
      expect(PasswordStrength.levelOf('Glance@2026'), isNot(PasswordStrengthLevel.weak));
    });
  });

  test('FR-1.14 / Change TC3: new password identical to old is rejected', () {
    expect(Validators.differentFromOld('Glance@2026', 'Glance@2026'), isNotNull);
    expect(Validators.differentFromOld('Glance@2027', 'Glance@2026'), isNull);
  });

  test('confirm password must match', () {
    expect(Validators.confirmPassword('Glance@2026', 'Glance@2026'), isNull);
    expect(Validators.confirmPassword('Glance@2025', 'Glance@2026'), isNotNull);
    expect(Validators.confirmPassword('', 'Glance@2026'), isNotNull);
  });

  test('profile: full name and optional phone (Table 3.16)', () {
    expect(Validators.fullName('Dr Ayesha Khan'), isNull);
    expect(Validators.fullName(''), isNotNull);
    expect(Validators.fullName('A'), isNotNull);
    expect(Validators.optionalPhone(''), isNull);
    expect(Validators.optionalPhone('+92 300 1234567'), isNull);
    expect(Validators.optionalPhone('phone!'), isNotNull);
  });

  test('feedback needs at least 10 characters (Table 3.28)', () {
    expect(Validators.feedbackMessage(''), isNotNull);
    expect(Validators.feedbackMessage('too short'), isNotNull);
    expect(Validators.feedbackMessage('Camera froze on capture'), isNull);
  });
}
