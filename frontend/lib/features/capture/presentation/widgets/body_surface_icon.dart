import 'package:flutter/material.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// UI-only mapping so the domain enum stays pure Dart.
extension BodySurfaceIcon on BodySurface {
  IconData get icon => switch (this) {
        BodySurface.oral => Icons.sentiment_satisfied_alt_rounded,
        BodySurface.nails => Icons.back_hand_outlined,
        BodySurface.conjunctiva => Icons.visibility_outlined,
        BodySurface.tongue => Icons.mood_outlined,
        BodySurface.palm => Icons.pan_tool_outlined,
      };
}
