import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// Phase 2 placeholder: wraps any surface card/section, blurs it, blocks all
/// taps and overlays the "Surface N — Coming Soon" title.
///
/// Use it around the SAME widget an active surface would show, so the layout
/// stays identical and the card can simply be un-wrapped in Phase 2.
class ComingSoonSurface extends StatelessWidget {
  const ComingSoonSurface({
    super.key,
    required this.surface,
    required this.child,
    this.borderRadius = 16,
    this.compact = false,
  });

  final BodySurface surface;
  final Widget child;
  final double borderRadius;

  /// Smaller label for tiny chips (e.g. the dashboard strip).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final title = surface.displayTitle;
    return Semantics(
      // Screen readers announce the placeholder, not the hidden surface.
      label: title,
      enabled: false,
      excludeSemantics: true,
      child: IgnorePointer(
        // Disables every tap/gesture of the wrapped card.
        child: ClipRRect(
          key: ValueKey('coming-soon-${surface.name}'),
          borderRadius: BorderRadius.circular(borderRadius),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 1) The original card, blurred and faded.
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                child: Opacity(opacity: 0.55, child: child),
              ),
              // 2) Frosted veil so the blur reads as intentional.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(110),
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(borderRadius),
                  ),
                ),
              ),
              // 3) The Coming Soon label.
              Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!compact) ...[
                      const Icon(Icons.lock_clock_outlined, size: 18, color: AppColors.textSecondary),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 11.5 : 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
