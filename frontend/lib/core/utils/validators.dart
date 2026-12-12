import 'package:glance_app/core/utils/password_strength.dart';

/// Simple form checks. Each returns an error message, or null when valid.
class Validators {
  Validators._();

  static final RegExp _emailRegex =
      RegExp(r'^[\w.+\-]+@([\w\-]+\.)+[\w\-]{2,}$');

  static String? fullName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter your full name';
    if (text.length < 2) return 'Your name looks too short';
    return null;
  }

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter your email address';
    if (!_emailRegex.hasMatch(text)) {
      return 'Enter a valid email, like name@hospital.com';
    }
    return null;
  }

  /// Login only needs a non-empty password.
  static String? requiredPassword(String? value) {
    if (value == null || value.isEmpty) return 'Enter your password';
    return null;
  }

  /// Signup rules: 8+ characters, upper, lower, a number and a special character.
  static String? newPassword(String? value) {
    if (value == null || value.isEmpty) return 'Create a password';
    if (!PasswordStrength.check(value).meetsMinimum) {
      return 'Use 8+ characters with upper and lower case letters, a number and a symbol (e.g. @ # !)';
    }
    return null;
  }

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) return 'Re-enter your password';
    if (value != original) return 'Passwords do not match';
    return null;
  }

  static final RegExp _phoneRegex = RegExp(r'^\+?[0-9\s\-]{7,15}$');

  /// Phone is optional, but when filled it must look like a phone number.
  static String? optionalPhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (!_phoneRegex.hasMatch(text)) return 'Enter a valid phone number';
    return null;
  }

  /// FR-1.14: the new password must not be the same as the old one.
  static String? differentFromOld(String? value, String oldPassword) {
    if (value != null && value == oldPassword) {
      return 'New password must be different from your current password';
    }
    return null;
  }

  /// Feedback / bug report text (min 10 characters).
  static String? feedbackMessage(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Please write your feedback';
    if (text.length < 10) return 'Please write at least 10 characters';
    return null;
  }
}
