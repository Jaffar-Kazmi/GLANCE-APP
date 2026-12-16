import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';

/// Rounded checkbox with a custom label widget.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.child,
    this.hasError = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget child;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final Color borderColor = value
        ? AppColors.primary
        : (hasError ? AppColors.error : AppColors.borderStrong);

    return Semantics(
      checked: value,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: value ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: borderColor, width: 1.6),
                  ),
                  child: value
                      ? const Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: Colors.white,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
