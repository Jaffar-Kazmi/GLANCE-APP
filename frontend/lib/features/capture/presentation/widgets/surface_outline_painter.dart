import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// Framing outlines per surface (FR-1.23).
class SurfaceOutline {
  static double aspect(BodySurface s) => switch (s) {
        BodySurface.oral => 1.25,
        BodySurface.nails => 0.72, // ONE fingernail, portrait (model trained on single nails)
        BodySurface.conjunctiva => 1.7,
        BodySurface.tongue => 0.95,
        BodySurface.palm => 0.85,
      };

  static Rect frameRect(Size size, BodySurface s) {
    const top = 150.0, bottom = 190.0;
    final availH = size.height - top - bottom;
    // The nail outline is smaller on purpose: the validator was trained on
    // close-up crops of ONE nail. A big outline makes people fill it with the
    // whole finger (mostly knuckle skin), which the model reads as palm or
    // scores below the 75% threshold.
    var w = size.width * (s == BodySurface.nails ? 0.55 : 0.82);
    var h = w / aspect(s);
    if (h > availH * 0.92) {
      h = availH * 0.92;
      w = h * aspect(s);
    }
    return Rect.fromCenter(center: Offset(size.width / 2, top + availH / 2), width: w, height: h);
  }

  static Path _union(List<Path> paths) =>
      paths.reduce((a, b) => Path.combine(PathOperation.union, a, b));

  static Path path(BodySurface s, Rect r) {
    switch (s) {
      case BodySurface.oral:
        return Path()..addOval(r);
      case BodySurface.conjunctiva:
        return Path()
          ..moveTo(r.left, r.center.dy)
          ..quadraticBezierTo(r.center.dx, r.top - r.height * 0.55, r.right, r.center.dy)
          ..quadraticBezierTo(r.center.dx, r.bottom + r.height * 0.55, r.left, r.center.dy)
          ..close();
      case BodySurface.tongue:
        return Path()
          ..moveTo(r.left + r.width * 0.08, r.top)
          ..lineTo(r.right - r.width * 0.08, r.top)
          ..cubicTo(r.right + r.width * 0.06, r.top + r.height * 0.4, r.right - r.width * 0.12, r.bottom, r.center.dx, r.bottom)
          ..cubicTo(r.left + r.width * 0.12, r.bottom, r.left - r.width * 0.06, r.top + r.height * 0.4, r.left + r.width * 0.08, r.top)
          ..close();
      case BodySurface.nails:
        // A single nail: rounded tip at the top, straighter cuticle edge below.
        return Path()
          ..addRRect(RRect.fromRectAndCorners(
            r,
            topLeft: Radius.circular(r.width / 2),
            topRight: Radius.circular(r.width / 2),
            bottomLeft: Radius.circular(r.width * 0.22),
            bottomRight: Radius.circular(r.width * 0.22),
          ));
      case BodySurface.palm:
        final palmTop = r.top + r.height * 0.42;
        final palm = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left, palmTop, r.width, r.bottom - palmTop), const Radius.circular(36)));
        final fingerW = r.width / 4.6;
        final gap = (r.width - 4 * fingerW) / 3;
        const lift = [0.10, 0.0, 0.04, 0.18];
        final parts = <Path>[palm];
        for (var i = 0; i < 4; i++) {
          final left = r.left + i * (fingerW + gap);
          final top = r.top + r.height * lift[i];
          parts.add(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(left, top, left + fingerW, palmTop + 30), Radius.circular(fingerW / 2))));
        }
        return _union(parts);
    }
  }
}

/// The photo kept after capture covers [cropRegion] (the outline's bounds
/// plus a small margin). These helpers redraw the outline inside that photo,
/// so the review screen can show ONLY the area inside the outline.
extension SurfaceOutlineCrop on BodySurface {
  static const double cropMargin = 0.04;

  /// Area of the camera view that is cut out of the photo.
  Rect cropRegion(Size view) {
    final frame = SurfaceOutline.frameRect(view, this);
    final b = SurfaceOutline.path(this, frame).getBounds();
    return b.inflate(math.max(b.width, b.height) * cropMargin).intersect(Offset.zero & view);
  }

  /// Width / height of the cropped photo (before any view clipping).
  double get cropAspect {
    const ref = Size(1000, 4000);
    final frame = SurfaceOutline.frameRect(ref, this);
    final b = SurfaceOutline.path(this, frame).getBounds();
    final r = b.inflate(math.max(b.width, b.height) * cropMargin);
    return r.width / r.height;
  }

  /// The outline shape scaled into a box of [box] (the cropped photo).
  Path outlineInBox(Size box) {
    const ref = Size(1000, 4000);
    final frame = SurfaceOutline.frameRect(ref, this);
    final b = SurfaceOutline.path(this, frame).getBounds();
    final r = b.inflate(math.max(b.width, b.height) * cropMargin);
    final sx = box.width / r.width, sy = box.height / r.height;
    // Column-major 4x4: scale, then move the region's corner to (0, 0).
    final m = Float64List.fromList(<double>[
      sx, 0, 0, 0, //
      0, sy, 0, 0, //
      0, 0, 1, 0, //
      -r.left * sx, -r.top * sy, 0, 1,
    ]);
    return SurfaceOutline.path(this, frame).transform(m);
  }
}

class OutlinePainter extends CustomPainter {
  OutlinePainter({required this.surface, required this.color});
  final BodySurface surface;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = SurfaceOutline.frameRect(size, surface);
    final cut = SurfaceOutline.path(surface, frame);

    // Dim everything except the outline area.
    final dim = Path()..addRect(Offset.zero & size);
    canvas.drawPath(
      Path.combine(PathOperation.difference, dim, cut),
      Paint()..color = Colors.black.withAlpha(150),
    );

    canvas.drawPath(
      cut,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = color,
    );

    // Corner brackets around the frame (scanner style).
    final b = frame.inflate(14);
    const len = 28.0;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    void corner(Offset c, double dx, double dy) {
      canvas.drawLine(c, c.translate(dx * len, 0), p);
      canvas.drawLine(c, c.translate(0, dy * len), p);
    }

    corner(b.topLeft, 1, 1);
    corner(b.topRight, -1, 1);
    corner(b.bottomLeft, 1, -1);
    corner(b.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(OutlinePainter old) => old.surface != surface || old.color != color;
}
