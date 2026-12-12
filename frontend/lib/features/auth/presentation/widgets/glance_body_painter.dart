import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class _Seg {
  _Seg(this.path, this.from, this.to) : metric = path.computeMetrics().first;
  final Path path;
  final ui.PathMetric metric;
  final double from; // overall draw value where this line starts
  final double to; // overall draw value where this line is finished
}

/// Geometry of the back-view body (540 x 680 design box).
class GlanceBody {
  GlanceBody._();

  static const Size box = Size(540, 680);

  /// Where the body sits inside the dashboard header (screen coordinates).
  /// The loading page flies the body to exactly this rect.
  static Rect headerRect(Size screen, double topPad) =>
      Rect.fromLTWH(screen.width - 140 + 14, topPad + 2, 140, 140 * 680 / 540);

  static const double headerHeight = 176; // + status bar inset

  // ---- helpers -----------------------------------------------------------
  static Path _smooth(List<Offset> p) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (var i = 0; i < p.length - 1; i++) {
      final p0 = i == 0 ? p[0] : p[i - 1];
      final p1 = p[i];
      final p2 = p[i + 1];
      final p3 = i + 2 < p.length ? p[i + 2] : p[i + 1];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path;
  }

  static Path _line(List<List<double>> pts) => _smooth([for (final q in pts) Offset(q[0], q[1])]);
  static List<List<double>> _mir(List<List<double>> pts) => [
        for (final q in pts) [540 - q[0], q[1]],
      ];

  // ---- silhouette: left arm bottom -> over the head -> right arm bottom ----
  static const List<List<double>> _outlinePts = [
    [7, 650], [24, 515], [47, 405], [60, 335], [72, 275], [102, 235], [168, 208], [214, 192],
    [220, 150], [210, 110], [209, 75], [222, 30], [257, 10], [302, 7], [342, 17], [362, 50],
    [365, 105], [360, 130], [364, 142], [352, 152], [346, 180], [352, 196],
    [392, 208], [438, 232], [468, 275], [480, 335], [493, 405], [516, 515], [533, 650],
  ];

  static final Path outline = _line(_outlinePts);
  static final Path silhouette = Path.from(outline)..close();

  // ---- inner lines ---------------------------------------------------------
  static const List<List<double>> _spine = [[270, 196], [270, 300], [270, 430], [270, 540], [270, 625]];
  static const List<List<double>> _scapula = [[192, 263], [197, 320], [215, 370], [240, 400]];
  static const List<List<double>> _lats = [[170, 392], [220, 478], [269, 563]];
  static const List<List<double>> _gapA = [[144, 380], [125, 470], [105, 560], [90, 648]];
  static const List<List<double>> _gapB = [[144, 380], [160, 450], [169, 535], [147, 650]];

  static final List<_Seg> segs = [
    _Seg(outline, 0.00, 0.50),
    _Seg(_line(_spine), 0.46, 0.60),
    _Seg(_line(_scapula), 0.58, 0.70),
    _Seg(_line(_mir(_scapula)), 0.58, 0.70),
    _Seg(_line(_lats), 0.66, 0.80),
    _Seg(_line(_mir(_lats)), 0.66, 0.80),
    _Seg(_line(_gapA), 0.74, 0.90),
    _Seg(_line(_mir(_gapA)), 0.74, 0.90),
    _Seg(_line(_gapB), 0.76, 0.92),
    _Seg(_line(_mir(_gapB)), 0.76, 0.92),
  ];

  // ---- muscle detail (soft glow lines used by the fill) ------------------------
  static const List<List<List<double>>> _muscleL = [
    [[240, 188], [200, 215], [150, 245]], // trapezius
    [[72, 285], [90, 262], [125, 258], [150, 275]], // deltoid
    [[70, 330], [80, 400], [95, 470]], // triceps outer
    [[115, 320], [120, 400], [125, 470]], // triceps inner
    [[150, 310], [190, 330], [235, 345]], // infraspinatus
    [[160, 360], [200, 375], [240, 385]], // teres
    [[110, 400], [130, 470], [170, 560], [230, 620]], // lat outer
    [[240, 215], [250, 260], [258, 330]], // upper back
  ];
  static const List<List<double>> _erectorL = [[255, 520], [257, 590], [262, 640]];
  static const List<List<List<double>>> _head = [
    [[240, 30], [262, 22], [300, 20], [335, 32]],
    [[228, 60], [262, 48], [310, 46], [350, 60]],
    [[338, 100], [344, 112], [341, 126]], // ear
    [[255, 150], [262, 185]],
    [[285, 150], [280, 185]],
  ];

  static final List<Path> muscles = [
    for (final m in _muscleL) ...[_line(m), _line(_mir(m))],
    _line(_erectorL),
    _line(_mir(_erectorL)),
    for (final m in _head) _line(m),
  ];

  // orange hot spots: right shoulder, lower back, right elbow
  static const List<Offset> hotspots = [Offset(440, 300), Offset(272, 560), Offset(488, 462)];
}

int _a(double o) => (o.clamp(0.0, 1.0) * 255).round();

/// The GLANCE body.
///  [draw]  0..1  line art draws itself (outline, spine, blades, lats, arm gaps)
///  [fill]  0..1  glowing anatomy fills in and the bottom fades out
///  [spots] 0..1  orange hot spots
///  [time]  seconds, only used for the spark flicker while drawing
class GlanceBodyPainter extends CustomPainter {
  GlanceBodyPainter({
    required this.draw,
    this.fill = 0,
    this.spots = 0,
    this.pulse = 0,
    this.time = 0,
    this.line = const Color(0xFF2E86E0),
    this.glow = const Color(0xFF3D8FE8),
    this.spot = const Color(0xFFFFA11C),
  });

  final double draw;
  final double fill;
  final double spots;
  final double pulse;
  final double time;
  final Color line;
  final Color glow;
  final Color spot;

  static final Paint _white = Paint()..color = Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / GlanceBody.box.width, size.height / GlanceBody.box.height);
    canvas.save();
    canvas.translate((size.width - GlanceBody.box.width * s) / 2, (size.height - GlanceBody.box.height * s) / 2);
    canvas.scale(s);

    const layer = Rect.fromLTWH(-60, -60, 660, 800);
    canvas.saveLayer(layer, Paint());
    _drawFill(canvas);
    _drawLines(canvas, s);
    // fade the lower part of the body into the background
    final bottomA = 1 - 0.97 * fill;
    canvas.drawRect(
      layer,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          const Offset(0, 430),
          const Offset(0, 660),
          [Colors.white, Color.fromRGBO(255, 255, 255, bottomA)],
        ),
    );
    canvas.restore();

    _drawSpots(canvas);
    canvas.restore();
  }

  // ------------------------------------------------------------------ fill
  void _drawFill(Canvas c) {
    if (fill <= 0) return;
    c.save();
    c.clipPath(GlanceBody.silhouette);

    c.drawPath(
      GlanceBody.silhouette,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(270, 0),
          const Offset(270, 650),
          [glow.withAlpha(_a(.78 * fill)), glow.withAlpha(_a(.55 * fill)), glow.withAlpha(_a(.22 * fill))],
          const [0, .5, 1],
        ),
    );
    // lighter centre of the back
    c.drawCircle(
      const Offset(270, 330),
      210,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(270, 330),
          210,
          [Colors.white.withAlpha(_a(.30 * fill)), Colors.white.withAlpha(0)],
        ),
    );
    // rim light just inside the edge (gives the 3D look)
    c.drawPath(
      GlanceBody.outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 30
        ..color = line.withAlpha(_a(.55 * fill))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    // muscle groups
    final soft = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 9
      ..color = Colors.white.withAlpha(_a(.30 * fill))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8
      ..color = Colors.white.withAlpha(_a(.38 * fill));
    for (final m in GlanceBody.muscles) {
      c.drawPath(m, soft);
      c.drawPath(m, thin);
    }
    c.restore();
  }

  // ----------------------------------------------------------------- lines
  void _drawLines(Canvas c, double s) {
    final lw = math.max(3.2, 1.7 / s);
    final glowP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = lw * 2.6
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, lw * 1.4)
      ..color = line.withAlpha(150);
    final coreP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = lw
      ..color = line;

    for (final g in GlanceBody.segs) {
      final p = ((draw - g.from) / (g.to - g.from)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final part = g.metric.extractPath(0, g.metric.length * p);
      c.drawPath(part, glowP);
      c.drawPath(part, coreP);
      if (p < 1) _spark(c, g.metric, p, lw);
    }
  }

  double _hash(int n) {
    final x = math.sin(n * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  /// White "lightning" tip: bright dot, crackling sparks and trailing glints.
  void _spark(Canvas c, ui.PathMetric m, double p, double lw) {
    final dist = m.length * p;
    final tip = m.getTangentForOffset(dist)?.position;
    if (tip == null) return;

    c.drawCircle(tip, lw * 3.4, Paint()..color = line.withAlpha(120)..maskFilter = MaskFilter.blur(BlurStyle.normal, lw * 2));
    c.drawCircle(tip, lw * 1.15, _white);

    final bucket = (time * 24).floor();
    final seed = m.length.round();
    final sp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = lw * 0.5
      ..color = Colors.white.withAlpha(210);
    for (var i = 0; i < 4; i++) {
      final ang = _hash(bucket * 7 + i + seed) * 2 * math.pi;
      final len = lw * (2.5 + 4 * _hash(bucket * 13 + i * 3 + seed));
      c.drawLine(tip, tip + Offset(math.cos(ang), math.sin(ang)) * len, sp);
    }
    for (var k = 1; k <= 3; k++) {
      final t = m.getTangentForOffset(math.max(0, dist - k * 11.0));
      if (t == null) continue;
      final j = (_hash(bucket * 5 + k + seed) - 0.5) * lw * 3;
      c.drawCircle(
        t.position + Offset(-t.vector.dy, t.vector.dx) * j,
        lw * (0.9 - 0.18 * k),
        Paint()..color = Colors.white.withAlpha(_a(.8 - .2 * k)),
      );
    }
  }

  // ------------------------------------------------------------- hot spots
  void _drawSpots(Canvas c) {
    if (spots <= 0) return;
    for (final h in GlanceBody.hotspots) {
      final r = 34 + 8 * pulse;
      c.drawCircle(
        h,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            h,
            r,
            [spot.withAlpha(_a(.95 * spots)), spot.withAlpha(_a(.35 * spots)), spot.withAlpha(0)],
            const [0, .5, 1],
          ),
      );
      c.drawCircle(h, 7, Paint()..color = const Color(0xFFFFD27A).withAlpha(_a(spots)));
    }
  }

  @override
  bool shouldRepaint(GlanceBodyPainter o) =>
      o.draw != draw ||
      o.fill != fill ||
      o.spots != spots ||
      o.pulse != pulse ||
      o.time != time ||
      o.line != line ||
      o.glow != glow;
}
