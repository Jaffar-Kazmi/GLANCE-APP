import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/password_strength.dart';

/// Strength bar + rule checklist. Updates itself as the user types.
class PasswordStrengthIndicator extends StatelessWidget {
  const PasswordStrengthIndicator({super.key, required this.controller});

  final TextEditingController controller;

  static const _fairColor = AppColors.riskModerate;
  static const _goodColor = Color(0xFF4F8FB8);

  int _filledBars(PasswordStrengthLevel level) {
    switch (level) {
      case PasswordStrengthLevel.empty:
        return 0;
      case PasswordStrengthLevel.weak:
        return 1;
      case PasswordStrengthLevel.fair:
        return 2;
      case PasswordStrengthLevel.good:
        return 3;
      case PasswordStrengthLevel.strong:
        return 4;
    }
  }

  Color _colorFor(PasswordStrengthLevel level) {
    switch (level) {
      case PasswordStrengthLevel.empty:
      case PasswordStrengthLevel.weak:
        return AppColors.riskHigh;
      case PasswordStrengthLevel.fair:
        return _fairColor;
      case PasswordStrengthLevel.good:
        return _goodColor;
      case PasswordStrengthLevel.strong:
        return AppColors.riskLow;
    }
  }

  String _labelFor(PasswordStrengthLevel level) {
    switch (level) {
      case PasswordStrengthLevel.empty:
        return '';
      case PasswordStrengthLevel.weak:
        return 'Weak';
      case PasswordStrengthLevel.fair:
        return 'Fair';
      case PasswordStrengthLevel.good:
        return 'Good';
      case PasswordStrengthLevel.strong:
        return 'Strong';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final String password = value.text;
        final level = PasswordStrength.levelOf(password);
        final rules = PasswordStrength.check(password);
        final int filled = _filledBars(level);
        final Color color = _colorFor(level);

        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: password.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: List.generate(4, (i) {
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: i == 3 ? 0 : 6,
                                    ),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: i < filled
                                            ? color
                                            : AppColors.border,
                                        borderRadius:
                                            BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 48,
                            child: Text(
                              _labelFor(level),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          _RuleChip(
                            label: '8+ characters',
                            met: rules.hasMinLength,
                          ),
                          _RuleChip(
                            label: 'Uppercase letter',
                            met: rules.hasUppercase,
                          ),
                          _RuleChip(
                            label: 'Lowercase letter',
                            met: rules.hasLowercase,
                          ),
                          _RuleChip(label: 'A number', met: rules.hasNumber),
                          _RuleChip(
                            label: 'A symbol (optional)',
                            met: rules.hasSymbol,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
          size: 16,
          color: met ? AppColors.riskLow : AppColors.borderStrong,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: met ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
