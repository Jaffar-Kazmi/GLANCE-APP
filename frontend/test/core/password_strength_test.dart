import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/utils/password_strength.dart';

void main() {
  group('PasswordStrength.check', () {
    test('detects every rule', () {
      final r = PasswordStrength.check('Glance@2026');
      expect(r.hasMinLength, isTrue);
      expect(r.hasUppercase, isTrue);
      expect(r.hasLowercase, isTrue);
      expect(r.hasNumber, isTrue);
      expect(r.hasSymbol, isTrue);
      expect(r.score, 5);
      expect(r.meetsMinimum, isTrue);
    });

    test('reports the missing rules', () {
      final r = PasswordStrength.check('abc');
      expect(r.hasMinLength, isFalse);
      expect(r.hasUppercase, isFalse);
      expect(r.hasLowercase, isTrue);
      expect(r.hasNumber, isFalse);
      expect(r.hasSymbol, isFalse);
      expect(r.score, 1);
      expect(r.meetsMinimum, isFalse);
    });

    test('length boundary is 8 characters', () {
      expect(PasswordStrength.check('Gl@1abc').hasMinLength, isFalse);
      expect(PasswordStrength.check('Gl@1abcd').hasMinLength, isTrue);
    });

    test('meetsMinimum needs all five rules', () {
      expect(PasswordStrength.check('glance@2026').meetsMinimum, isFalse);
      expect(PasswordStrength.check('GLANCE@2026').meetsMinimum, isFalse);
      expect(PasswordStrength.check('Glance@abcd').meetsMinimum, isFalse);
      expect(PasswordStrength.check('Glance2026').meetsMinimum, isFalse);
      expect(PasswordStrength.check('Glance@2026').meetsMinimum, isTrue);
    });
  });

  group('PasswordStrength.levelOf', () {
    test('empty password', () {
      expect(PasswordStrength.levelOf(''), PasswordStrengthLevel.empty);
    });
    test('short password is always weak, even with all character types', () {
      expect(PasswordStrength.levelOf('abc'), PasswordStrengthLevel.weak);
      expect(PasswordStrength.levelOf('Ab1@'), PasswordStrengthLevel.weak);
    });
    test('long password with one or two rules is weak', () {
      expect(PasswordStrength.levelOf('abcdefgh'), PasswordStrengthLevel.weak);
    });
    test('three rules is fair', () {
      expect(PasswordStrength.levelOf('Abcdefgh'), PasswordStrengthLevel.fair);
    });
    test('four rules is good', () {
      expect(PasswordStrength.levelOf('Abcdefg1'), PasswordStrengthLevel.good);
    });
    test('all five rules is strong', () {
      expect(PasswordStrength.levelOf('Abcdef1@'), PasswordStrengthLevel.strong);
      expect(PasswordStrength.levelOf('Glance@2026'), PasswordStrengthLevel.strong);
    });
  });
}
