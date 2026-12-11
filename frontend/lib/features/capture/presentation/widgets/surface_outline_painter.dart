import 'package:flutter/material.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// Framing outlines per surface (FR-1.23).
class SurfaceOutline {
  static double aspect(BodySurface s) => switch (s) {
        BodySurface.oral => 1.25,
        BodySurface.nails => 1.3,
        BodySurface.conjunctiva => 1.7,
        BodySurface.tongue => 0.95,
        BodySurface.palm => 0.85,
      };

  static Rect frameRect(Size size, BodySurface s) {
    const top = 150.0, bottom = 190.0;
    final availH = size.height - top - bottom;
    var w = size.width * 0.82;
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
        final pillW = r.width / 4.7;
        final gap = (r.width - 4 * pillW) / 3;
        final paths = <Path>[];
        for (var i = 0; i < 4; i++) {
          final left = r.left + i * (pillW + gap);
          paths.add(Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, r.top, pillW, r.height), Radius.circular(pillW / 2))));
        }
        return Path()..addPath(paths.reduce((a, b) => Path.combine(PathOperation.union, a, b)), Offset.zero);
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
