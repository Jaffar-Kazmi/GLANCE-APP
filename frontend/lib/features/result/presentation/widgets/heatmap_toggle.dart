import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';

/// A clear "Heatmap  [Off | On]" switch shown above each Grad-CAM image.
/// The clinician taps On to lay the heatmap over the photo and Off to see the
/// plain photo again, as many times as they like.
class HeatmapToggle extends StatelessWidget {
  const HeatmapToggle({
    super.key,
    required this.isOn,
    required this.onChanged,
  });

  final bool isOn;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Heatmap',
      toggled: isOn,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.mist,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Segment(
              key: const ValueKey('heatmap-off'),
              label: 'Off',
              icon: Icons.visibility_off_rounded,
              selected: !isOn,
              onTap: () => onChanged(false),
            ),
            _Segment(
              key: const ValueKey('heatmap-on'),
              label: 'On',
              icon: Icons.local_fire_department_rounded,
              selected: isOn,
              onTap: () => onChanged(true),
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.textSecondary;
    return GestureDetector(
      onTap: selected ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg)),
          ],
        ),
      ),
    );
  }
}
