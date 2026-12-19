import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';

/// Shared, mutable numbers describing the glass orb. The page writes to it
/// every frame, the painters only read from it.
class OrbModel {
  Offset center = Offset.zero;
  double radius = 30;

  /// 0 = finger up, 1 = finger pressing (neon ring + swell).
  double press = 0;

  /// 0 = big dome at the bottom (splash), 1 = small orb at home position.
  double k = 0;
}

// ───────────────────────── Bubbles ─────────────────────────

/// One glossy health bubble. It is launched from the orb and springs to [target].
class HealthBubble {
  HealthBubble({
    required this.icon,
    required this.color,
    required this.radius,
    required this.target,
    required this.stiffness,
    required this.phase,
    required this.kick,
  });

  final IconData icon;
  final Color color;
  final double radius;
  final Offset target;
  final double stiffness;
  final double phase;
  final Offset kick;

  Offset pos = Offset.zero;
  Offset vel = Offset.zero;
  double scale = 0;
  bool launched = false;

  late final TextPainter glyph = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        fontSize: 40,
        color: Colors.white,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

/// Creates, moves and paints the fountain of bubbles.
class BubbleField extends ChangeNotifier {
  // Health-screening themed icons (eyes, nails/palm, tongue, heart, etc.)
  static const List<IconData> _icons = [
    Icons.visibility_rounded,
    Icons.front_hand_rounded,
    Icons.favorite_rounded,
    Icons.monitor_heart_rounded,
    Icons.health_and_safety_rounded,
    Icons.water_drop_rounded,
    Icons.bloodtype_rounded,
    Icons.medical_services_rounded,
    Icons.vaccines_rounded,
    Icons.biotech_rounded,
    Icons.psychology_rounded,
    Icons.camera_alt_rounded,
    Icons.document_scanner_rounded,
    Icons.fingerprint_rounded,
    Icons.face_retouching_natural_rounded,
    Icons.shield_rounded,
    Icons.medication_rounded,
    Icons.air_rounded,
    Icons.spa_rounded,
    Icons.insights_rounded,
  ];

  // Mostly the GLANCE slate-blue family, plus a few risk-colour accents.
  static const List<Color> _palette = [
    Color(0xFF445D71),
    Color(0xFF2D4660),
    Color(0xFF4F7FA3),
    Color(0xFF5B9BC4),
    Color(0xFF3FA7A0),
    Color(0xFF7C8FD6),
    Color(0xFF2E9E6B),
    Color(0xFFE0A100),
    Color(0xFFC8453F),
    Color(0xFF1E3248),
  ];

  final List<HealthBubble> _bubbles = <HealthBubble>[];
  Size _builtFor = Size.zero;
  double _clock = 0; // seconds since the fountain started
  double _time = 0; // for idle floating

  void _build(Size size, Offset home, double homeR) {
    _builtFor = size;
    _bubbles.clear();
    final rnd = math.Random(11);
    final double topY = -8;
    final double botY = home.dy - homeR - 26;
    final double w = size.width;

    final placed = <({Offset c, double r})>[];
    int tries = 0;
    while (placed.length < 78 && tries < 9000) {
      tries++;
      final double t = math.pow(rnd.nextDouble(), 0.8).toDouble(); // 0 top, 1 bottom
      final double y = ui.lerpDouble(topY, botY, t)!;
      // Fan shape: narrow near the orb, wide at the top.
      final double span = ui.lerpDouble(w * 0.62, 26, t)!;
      final double x = w / 2 + (rnd.nextDouble() * 2 - 1) * span;
      final double r = ui.lerpDouble(26, 12, t)! * (0.78 + rnd.nextDouble() * 0.4);
      final c = Offset(x, y);
      bool ok = true;
      for (final p in placed) {
        if ((p.c - c).distance < p.r + r - 2) {
          ok = false;
          break;
        }
      }
      if (ok) placed.add((c: c, r: r));
    }

    // Closest to the orb launches first so the cloud grows upwards.
    placed.sort((a, b) =>
        (a.c - home).distance.compareTo((b.c - home).distance));

    for (int i = 0; i < placed.length; i++) {
      final p = placed[i];
      final double a = (rnd.nextDouble() - 0.5) * 1.6;
      _bubbles.add(
        HealthBubble(
          icon: _icons[rnd.nextInt(_icons.length)],
          color: _palette[rnd.nextInt(_palette.length)],
          radius: p.r,
          target: p.c,
          stiffness: 34 + rnd.nextDouble() * 22,
          phase: rnd.nextDouble() * math.pi * 2,
          kick: Offset(math.sin(a) * 140, -240 - rnd.nextDouble() * 160),
        ),
      );
    }
  }

  void update({
    required double dt,
    required Size size,
    required Offset home,
    required double homeR,
    required Offset orbCenter,
    required bool open,
  }) {
    if (size != _builtFor) _build(size, home, homeR);
    _time += dt;

    if (open) {
      _clock += dt;
    } else {
      _clock = 0;
    }

    for (int i = 0; i < _bubbles.length; i++) {
      final b = _bubbles[i];
      if (open) {
        if (!b.launched && _clock >= 0.15 + i * 0.04) {
          b.launched = true;
          b.pos = orbCenter;
          b.vel = b.kick;
          b.scale = 0.25;
        }
      } else if (b.launched) {
        // Pull everything back into nothing when the splash returns.
        b.scale -= dt * 3.2;
        if (b.scale <= 0) {
          b.scale = 0;
          b.launched = false;
        }
      }
      if (!b.launched) continue;

      if (open) {
        final Offset acc = (b.target - b.pos) * b.stiffness - b.vel * 6.5;
        b.vel += acc * dt;
        b.pos += b.vel * dt;
        b.scale += (1 - b.scale) * (1 - math.exp(-dt * 7));
      } else {
        b.pos += (orbCenter - b.pos) * (1 - math.exp(-dt * 6));
      }
    }
    notifyListeners();
  }

  void paint(Canvas canvas) {
    for (final b in _bubbles) {
      if (!b.launched || b.scale < 0.02) continue;
      final double bob = math.sin(_time * 1.4 + b.phase) * 1.6;
      final Offset c = b.pos + Offset(0, bob);
      final double r = b.radius * b.scale;
      _paintBubble(canvas, b, c, r);
    }
  }

  void _paintBubble(Canvas canvas, HealthBubble b, Offset c, double r) {
    final hsl = HSLColor.fromColor(b.color);
    final Color light =
        hsl.withLightness((hsl.lightness + 0.28).clamp(0.0, 0.92)).toColor();
    final Color dark =
        hsl.withLightness((hsl.lightness - 0.16).clamp(0.05, 1.0)).toColor();

    canvas.save();
    canvas.translate(c.dx, c.dy);

    // soft contact shadow
    canvas.drawCircle(
      Offset(0, r * 0.14),
      r,
      Paint()..color = AppColors.primaryDeep.withAlpha(34),
    );

    final Rect rect = Rect.fromCircle(center: Offset.zero, radius: r);
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.45),
          radius: 1.05,
          colors: [light, b.color, dark],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // icon
    final double s = (r * 1.05) / 40;
    canvas.save();
    canvas.translate(-b.glyph.width * s / 2, -b.glyph.height * s / 2);
    canvas.scale(s, s);
    b.glyph.paint(canvas, Offset.zero);
    canvas.restore();

    // glass rim + specular highlight
    canvas.drawCircle(
      Offset.zero,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r * 0.06)
        ..color = Colors.white.withAlpha(95),
    );
    final Rect hl = Rect.fromCenter(
      center: Offset(-r * 0.32, -r * 0.5),
      width: r * 0.75,
      height: r * 0.4,
    );
    canvas.drawOval(
      hl,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withAlpha(190), Colors.white.withAlpha(0)],
        ).createShader(hl),
    );

    canvas.restore();
  }
}

class BubblesPainter extends CustomPainter {
  BubblesPainter(this.field) : super(repaint: field);
  final BubbleField field;

  @override
  void paint(Canvas canvas, Size size) => field.paint(canvas);

  @override
  bool shouldRepaint(covariant BubblesPainter old) => false;
}

// ───────────────────────── Glass orb / dome ─────────────────────────

class GlassOrbPainter extends CustomPainter {
  GlassOrbPainter(this.orb, Listenable repaint) : super(repaint: repaint);
  final OrbModel orb;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = orb.center;
    final double r = orb.radius;
    final Rect rect = Rect.fromCircle(center: c, radius: r);
    final double k = orb.k.clamp(0.0, 1.0).toDouble();

    // soft shadow
    canvas.drawCircle(
      c.translate(0, r * 0.05),
      r,
      Paint()
        ..color = AppColors.primaryDeep.withAlpha(22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(6, r * 0.10)),
    );

    // glass body
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.55),
          radius: 1.0,
          colors: [
            Colors.white.withAlpha(215),
            Colors.white.withAlpha(95),
            AppColors.primary.withAlpha(26),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );

    // iridescent rim
    canvas.drawCircle(
      c,
      r - 0.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, r * 0.012 + 1)
        ..shader = SweepGradient(
          transform: const GradientRotation(-math.pi / 3),
          colors: [
            const Color(0xFF9FE3D0).withAlpha(190),
            const Color(0xFF9DB8FF).withAlpha(190),
            const Color(0xFFE8A8D8).withAlpha(170),
            const Color(0xFFF3D9A0).withAlpha(160),
            const Color(0xFF9FE3D0).withAlpha(190),
          ],
        ).createShader(rect),
    );

    // specular highlight
    final Rect hl = Rect.fromCenter(
      center: c.translate(-r * 0.36, -r * 0.42),
      width: r * 0.8,
      height: r * 0.55,
    );
    canvas.drawOval(
      hl,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withAlpha(235), Colors.white.withAlpha(0)],
        ).createShader(hl),
    );

    // neon ring while pressing
    final double p = orb.press.clamp(0.0, 1.0).toDouble();
    if (p > 0.01) {
      final double half = ui.lerpDouble(0.62, math.pi, k)!; // crescent -> full ring
      final double start = -math.pi / 2 - half;
      final double sweep = half * 2;
      final Rect ringRect = Rect.fromCircle(center: c, radius: r * 0.965);
      final double w = (r * 0.07).clamp(3.0, 16.0).toDouble();

      canvas.drawArc(
        ringRect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 1.9
          ..color = const Color(0xFF3D7BFF).withAlpha((200 * p).round())
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 1.6),
      );
      canvas.drawArc(
        ringRect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.7
          ..color = const Color(0xFF7FB2FF).withAlpha((235 * p).round()),
      );
    }
  }

  @override
  bool shouldRepaint(covariant GlassOrbPainter old) => false;
}
