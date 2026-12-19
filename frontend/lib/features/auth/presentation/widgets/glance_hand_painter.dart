import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Geometry of the GLANCE hand (palm facing the camera, nails visible).
/// Built once in a 200 x 270 box and cached.
class GlanceHand {
  GlanceHand._();

  static const Size box = Size(200, 270);

  static Path _rr(double l, double t, double r, double b, double rad) =>
      Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));

  // Palm + 4 fingers + thumb + wrist merged into ONE clean outline.
  static final Path outline = () {
    var p = _rr(45, 120, 155, 228, 34);
    const fingers = <List<double>>[
      [47, 44, 69, 140],
      [74, 24, 96, 140],
      [101, 38, 123, 140],
      [128, 72, 150, 140],
    ];
    for (final f in fingers) {
      p = Path.combine(PathOperation.union, p, _rr(f[0], f[1], f[2], f[3], 11));
    }
    final thumb = _rr(-11, -80, 11, 0, 11)
        .transform((Matrix4.identity()..translate(58.0, 205.0)..rotateZ(-0.63)).storage);
    p = Path.combine(PathOperation.union, p, thumb);
    p = Path.combine(PathOperation.union, p, _rr(62, 200, 138, 266, 14));
    return p;
  }();

  // Palm lines (heart, head, life).
  static final Path creases = Path()
    ..moveTo(54, 158)
    ..cubicTo(80, 146, 115, 146, 146, 160)
    ..moveTo(52, 178)
    ..cubicTo(85, 176, 115, 184, 140, 200)
    ..moveTo(72, 142)
    ..cubicTo(62, 172, 70, 200, 98, 214);

  // Nail beds (the "Nails" surface of the screening).
  static final Path nails = () {
    final p = Path();
    for (final f in const <List<double>>[
      [47, 44],
      [74, 24],
      [101, 38],
      [128, 72],
    ]) {
      p.addRRect(RRect.fromLTRBR(f[0] + 4, f[1] + 5, f[0] + 18, f[1] + 27, const Radius.circular(7)));
    }
    return p;
  }();

  // Warm "blood flow" hot spots: palm centre and two nail beds.
  static const List<Offset> hotspots = [Offset(100, 175), Offset(85, 40), Offset(112, 54)];

  static final List<ui.PathMetric> outlineMetrics = outline.computeMetrics().toList();
  static final List<ui.PathMetric> creaseMetrics = creases.computeMetrics().toList();
}

int _a(double o) => (o.clamp(0.0, 1.0) * 255).round();

/// Neon line-art hand.
/// [draw] 0..1  outline draws itself, [fill] 0..1 glowing fill + hotspots,
/// [pulse] 0..1 breathing of the hotspots.
class GlanceHandPainter extends CustomPainter {
  GlanceHandPainter({
    required this.draw,
    this.fill = 0,
    this.pulse = 0,
    this.line = const Color(0xFF3F8FD6),
    this.hot = const Color(0xFFFF6B57),
  });

  final double draw;
  final double fill;
  final double pulse;
  final Color line;
  final Color hot;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / GlanceHand.box.width, size.height / GlanceHand.box.height);
    canvas.save();
    canvas.translate((size.width - GlanceHand.box.width * s) / 2, (size.height - GlanceHand.box.height * s) / 2);
    canvas.scale(s);

    // 1) glowing fill
    if (fill > 0) {
      canvas.drawPath(
        GlanceHand.outline,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(100, 20),
            const Offset(100, 266),
            [line.withAlpha(_a(.50 * fill)), line.withAlpha(_a(.10 * fill))],
          ),
      );
      canvas.drawPath(
        GlanceHand.nails,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = Colors.white.withAlpha(_a(.8 * fill)),
      );
    }

    // 2) neon outline (soft glow + crisp core)
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
      ..color = line.withAlpha(140);
    final core = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = line;

    for (final m in GlanceHand.outlineMetrics) {
      final part = m.extractPath(0, m.length * draw);
      canvas.drawPath(part, glow);
      canvas.drawPath(part, core);
    }
    final creaseT = ((draw - .5) / .5).clamp(0.0, 1.0);
    for (final m in GlanceHand.creaseMetrics) {
      canvas.drawPath(m.extractPath(0, m.length * creaseT), core..strokeWidth = 1.3);
    }

    // 3) glowing pen tip while drawing
    if (draw > 0 && draw < 1) {
      final m = GlanceHand.outlineMetrics.first;
      final t = m.getTangentForOffset(m.length * draw);
      if (t != null) {
        canvas.drawCircle(t.position, 6, Paint()..color = line.withAlpha(110)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
        canvas.drawCircle(t.position, 2.2, Paint()..color = Colors.white);
      }
    }

    // 4) pulsing hot spots
    if (fill > 0) {
      for (final h in GlanceHand.hotspots) {
        final r = 13 + 5 * pulse;
        canvas.drawCircle(
          h,
          r,
          Paint()
            ..shader = ui.Gradient.radial(h, r, [
              hot.withAlpha(_a(.85 * fill)),
              hot.withAlpha(_a(.25 * fill)),
              hot.withAlpha(0),
            ], const [0.0, 0.55, 1.0]),
        );
        canvas.drawCircle(h, 2.6, Paint()..color = Colors.white.withAlpha(_a(fill)));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(GlanceHandPainter o) =>
      o.draw != draw || o.fill != fill || o.pulse != pulse || o.line != line || o.hot != hot;
}
