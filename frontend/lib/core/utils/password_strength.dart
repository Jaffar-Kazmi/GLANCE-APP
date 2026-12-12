/// Checks how strong a password is. Pure Dart, no Flutter.
enum PasswordStrengthLevel { empty, weak, fair, good, strong }

class PasswordRules {
  const PasswordRules({
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasNumber,
    required this.hasSymbol,
  });

  final bool hasMinLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasNumber;
  final bool hasSymbol;

  int get score => [
        hasMinLength,
        hasUppercase,
        hasLowercase,
        hasNumber,
        hasSymbol,
      ].where((rule) => rule).length;

  /// Backend rule: 8+ chars, upper, lower, number AND a special character.
  bool get meetsMinimum =>
      hasMinLength && hasUppercase && hasLowercase && hasNumber && hasSymbol;
}

class PasswordStrength {
  PasswordStrength._();

  static PasswordRules check(String password) {
    return PasswordRules(
      hasMinLength: password.length >= 8,
      hasUppercase: RegExp(r'[A-Z]').hasMatch(password),
      hasLowercase: RegExp(r'[a-z]').hasMatch(password),
      hasNumber: RegExp(r'[0-9]').hasMatch(password),
      hasSymbol: RegExp(r'[^A-Za-z0-9]').hasMatch(password),
    );
  }

  static PasswordStrengthLevel levelOf(String password) {
    if (password.isEmpty) return PasswordStrengthLevel.empty;
    final rules = check(password);
    if (!rules.hasMinLength) return PasswordStrengthLevel.weak;
    switch (rules.score) {
      case 5:
        return PasswordStrengthLevel.strong;
      case 4:
        return PasswordStrengthLevel.good;
      case 3:
        return PasswordStrengthLevel.fair;
      default:
        return PasswordStrengthLevel.weak;
    }
  }
}
