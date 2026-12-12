import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/auth/presentation/widgets/glance_hand_painter.dart';

/// Medical scene for the splash, built piece by piece on a 360 x 290 canvas:
/// ground -> clinician -> hospital + clouds -> phone scanning a hand ->
/// blood drop -> eye bubble -> ambulance -> map-style pin.
///
/// [sec] is the time on the splash timeline in seconds.
class SplashScenePainter extends CustomPainter {
  SplashScenePainter({required this.sec});

  final double sec;

  static const Size box = Size(360, 290);

  // palette (kept inside the GLANCE slate-blue / white theme)
  static const Color _ground = Color(0xFFE9EFF5);
  static const Color _bld = Color(0xFFDFE8F0);
  static const Color _bld2 = Color(0xFFE9F0F6);
  static const Color _win = Color(0xFFF6F9FC);
  static const Color _outline = Color(0xFFCFDAE5);
  static const Color _dark = Color(0xFF2E3C4B);
  static const Color _blue = Color(0xFF3F8FD6);
  static const Color _coral = Color(0xFFE5534B);
  static const Color _skin = Color(0xFFF1CBA9);

  double _w(double a, double b, [Curve c = Curves.easeOut]) =>
      c.transform(((sec - a) / (b - a)).clamp(0.0, 1.0));

  Paint _f(Color c) => Paint()..color = c;
  Paint _s(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _alpha(Canvas c, double a, VoidCallback draw) {
    if (a <= 0) return;
    if (a >= 1) {
      draw();
      return;
    }
    c.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, a));
    draw();
    c.restore();
  }

  void _scaleAt(Canvas c, Offset anchor, double s, VoidCallback draw) {
    c.save();
    c.translate(anchor.dx, anchor.dy);
    c.scale(s);
    c.translate(-anchor.dx, -anchor.dy);
    draw();
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / box.width);

    _drawGround(canvas);
    _drawCity(canvas);
    _drawPhone(canvas);
    _drawClinician(canvas);
    _drawAmbulance(canvas);
    _drawPin(canvas);
    _drawEyeBubble(canvas);

    canvas.restore();
  }

  // ---------------------------------------------------------------- ground
  void _drawGround(Canvas c) {
    final t = _w(0.3, 0.9, Curves.easeOutCubic);
    if (t <= 0) return;
    c.drawOval(Rect.fromCenter(center: const Offset(180, 262), width: 330 * t, height: 40 * t), _f(_ground));
    _alpha(c, t, () {
      final g = _s(const Color(0xFFB7C6D3), 1.3);
      for (final x in const [58.0, 92.0, 300.0, 330.0]) {
        c.drawLine(Offset(x, 262), Offset(x - 3, 254), g);
        c.drawLine(Offset(x, 262), Offset(x + 1, 252), g);
        c.drawLine(Offset(x, 262), Offset(x + 4, 255), g);
      }
    });
  }

  // ------------------------------------------------- hospital + clouds
  void _drawCity(Canvas c) {
    final t = _w(1.2, 2.1, Curves.easeOutCubic);
    if (t <= 0) return;
    _alpha(c, t, () {
      c.save();
      c.translate(0, 26 * (1 - t));

      // clouds (slow drift)
      final drift = math.sin(sec * 0.7) * 4;
      _cloud(c, 300 + drift, 54, 1.0);
      _cloud(c, 205 - drift, 34, 0.7);
      _cloud(c, 60 + drift, 40, 0.6);

      // small building behind the clinician
      c.drawRRect(RRect.fromLTRBR(212, 132, 242, 258, const Radius.circular(4)), _f(_bld2));
      _windows(c, 218, 144, 2, 5, 9, 10, 6, 14);

      // hospital
      c.drawRRect(RRect.fromLTRBR(236, 96, 306, 258, const Radius.circular(4)), _f(_bld));
      c.drawCircle(const Offset(271, 114), 12, _f(Colors.white));
      c.drawRect(const Rect.fromLTWH(268.5, 106, 5, 16), _f(_coral));
      c.drawRect(const Rect.fromLTWH(263, 111.5, 16, 5), _f(_coral));
      _windows(c, 243, 138, 3, 5, 12, 10, 6, 14);

      // right building
      c.drawRRect(RRect.fromLTRBR(308, 142, 348, 258, const Radius.circular(4)), _f(_bld2));
      _windows(c, 315, 154, 2, 4, 11, 10, 6, 16);
      c.restore();
    });
  }

  void _windows(Canvas c, double x, double y, int cols, int rows, double w, double h, double gx, double gy) {
    for (var r = 0; r < rows; r++) {
      for (var k = 0; k < cols; k++) {
        c.drawRRect(
          RRect.fromLTRBR(x + k * (w + gx), y + r * (h + gy), x + k * (w + gx) + w, y + r * (h + gy) + h, const Radius.circular(2)),
          _f(_win),
        );
      }
    }
  }

  void _cloud(Canvas c, double cx, double cy, double s) {
    final p = _f(const Color(0xFFEEF2F6));
    c.drawCircle(Offset(cx, cy), 13 * s, p);
    c.drawCircle(Offset(cx + 15 * s, cy + 3 * s), 10 * s, p);
    c.drawCircle(Offset(cx - 15 * s, cy + 4 * s), 9 * s, p);
    c.drawRRect(RRect.fromLTRBR(cx - 24 * s, cy + 2 * s, cx + 25 * s, cy + 14 * s, Radius.circular(7 * s)), p);
  }

  // ----------------------------------------------------------------- phone
  void _drawPhone(Canvas c) {
    final t = _w(1.9, 2.7, Curves.easeOutBack);
    if (t <= 0) return;
    _alpha(c, (t * 2).clamp(0.0, 1.0), () {
      _scaleAt(c, const Offset(90, 236), t, () {
        c.drawRRect(RRect.fromLTRBR(40, 64, 140, 236, const Radius.circular(18)), _f(_dark));
        c.drawRRect(RRect.fromLTRBR(46, 70, 134, 230, const Radius.circular(13)), _f(const Color(0xFFEAF2F9)));
        c.drawRRect(RRect.fromLTRBR(76, 72, 104, 78, const Radius.circular(3)), _f(_dark));

        // faint grid on the screen
        final grid = _s(const Color(0xFFD5E3F0), 1);
        for (var i = 0; i < 6; i++) {
          c.drawLine(Offset(52, 92 + i * 24.0), Offset(128, 92 + i * 24.0), grid);
        }

        // scan frame corners
        final fr = _s(_blue.withAlpha(190), 2);
        const l = 54.0, r = 126.0, tp = 90.0, b = 216.0, k = 10.0;
        for (final p in const [
          [l, tp, 1.0, 1.0],
          [r, tp, -1.0, 1.0],
          [l, b, 1.0, -1.0],
          [r, b, -1.0, -1.0],
        ]) {
          c.drawLine(Offset(p[0], p[1]), Offset(p[0] + p[2] * k, p[1]), fr);
          c.drawLine(Offset(p[0], p[1]), Offset(p[0], p[1] + p[3] * k), fr);
        }

        // the hand being scanned (same hand as the dashboard)
        c.save();
        c.translate(58, 98);
        GlanceHandPainter(
          draw: _w(2.5, 3.6, Curves.easeInOut),
          fill: _w(3.6, 4.3),
          pulse: 0.5 + 0.5 * math.sin(sec * 3),
          line: _blue,
          hot: _coral,
        ).paint(c, const Size(64, 112));
        c.restore();

        // moving scan line
        if (sec > 3.7) {
          final y = 94 + 118 * (((sec - 3.7) * 0.7) % 1.0);
          c.drawLine(Offset(56, y), Offset(124, y), _s(_blue.withAlpha(150), 2));
        }
      });
    });

    // blood drop falling onto the screen
    final td = _w(3.1, 3.9, Curves.bounceOut);
    if (td > 0) {
      _alpha(c, math.min(1, td * 3), () {
        final dy = -60 * (1 - td);
        _drop(c, Offset(121, 84 + dy), 1.0, _coral);
      });
    }
  }

  void _drop(Canvas c, Offset o, double s, Color col) {
    final p = Path()
      ..moveTo(o.dx, o.dy - 11 * s)
      ..cubicTo(o.dx + 9 * s, o.dy - 1 * s, o.dx + 8 * s, o.dy + 8 * s, o.dx, o.dy + 8 * s)
      ..cubicTo(o.dx - 8 * s, o.dy + 8 * s, o.dx - 9 * s, o.dy - 1 * s, o.dx, o.dy - 11 * s)
      ..close();
    c.drawPath(p, _f(col));
    c.drawCircle(Offset(o.dx - 2.5 * s, o.dy + 2 * s), 1.6 * s, _f(Colors.white.withAlpha(170)));
  }

  // ------------------------------------------------------------- clinician
  void _drawClinician(Canvas c) {
    final t = _w(0.6, 1.4, Curves.easeOutBack);
    if (t <= 0) return;
    const cx = 187.0;
    _alpha(c, (t * 2.5).clamp(0.0, 1.0), () {
      c.save();
      c.translate(0, 30 * (1 - t));

      // legs + shoes
      c.drawRRect(RRect.fromLTRBR(cx - 14, 208, cx - 2, 258, const Radius.circular(4)), _f(const Color(0xFF3A4856)));
      c.drawRRect(RRect.fromLTRBR(cx + 2, 208, cx + 14, 258, const Radius.circular(4)), _f(const Color(0xFF3A4856)));
      c.drawRRect(RRect.fromLTRBR(cx - 17, 252, cx - 2, 261, const Radius.circular(3)), _f(const Color(0xFF222C36)));
      c.drawRRect(RRect.fromLTRBR(cx + 2, 252, cx + 17, 261, const Radius.circular(3)), _f(const Color(0xFF222C36)));

      // left arm (toward the big phone), pointing at the screen
      final armL = Path()
        ..moveTo(cx - 19, 150)
        ..lineTo(cx - 36, 160)
        ..lineTo(cx - 44, 140);
      c.drawPath(armL, _s(_outline, 11));
      c.drawPath(armL, _s(Colors.white, 9));
      c.drawCircle(const Offset(cx - 44.5, 136.5), 4.6, _f(_skin));

      // coat
      final coat = RRect.fromLTRBR(cx - 22, 138, cx + 22, 220, const Radius.circular(12));
      c.drawRRect(coat, _f(Colors.white));
      c.drawRRect(coat, _s(_outline, 1.2));
      // scrubs collar
      c.drawPath(
        Path()
          ..moveTo(cx - 8, 138)
          ..lineTo(cx + 8, 138)
          ..lineTo(cx, 159)
          ..close(),
        _f(AppColors.primary),
      );
      // stethoscope
      final st = Path()
        ..moveTo(cx - 9, 141)
        ..cubicTo(cx - 15, 160, cx - 3, 170, cx - 3, 177);
      c.drawPath(st, _s(_blue, 2.2));
      c.drawCircle(const Offset(cx - 3, 179), 3.2, _f(_blue));

      // right arm holding a phone
      final armR = Path()
        ..moveTo(cx + 19, 150)
        ..lineTo(cx + 35, 168)
        ..lineTo(cx + 34, 146);
      c.drawPath(armR, _s(_outline, 11));
      c.drawPath(armR, _s(Colors.white, 9));
      c.drawRRect(RRect.fromLTRBR(cx + 27, 122, cx + 41, 146, const Radius.circular(3)), _f(_dark));
      c.drawRRect(RRect.fromLTRBR(cx + 29, 125, cx + 39, 140, const Radius.circular(2)), _f(const Color(0xFFCFE6F7)));
      c.drawCircle(const Offset(cx + 34, 146), 4.6, _f(_skin));

      // neck + head + hair + face
      c.drawRect(const Rect.fromLTWH(cx - 4, 128, 8, 12), _f(_skin));
      c.drawCircle(const Offset(cx, 117), 15, _f(_skin));
      c.drawPath(
        Path()
          ..addArc(Rect.fromCircle(center: const Offset(cx, 116), radius: 15.8), math.pi, math.pi)
          ..close(),
        _f(const Color(0xFF2B3440)),
      );
      c.drawCircle(const Offset(cx - 5, 119), 1.3, _f(const Color(0xFF2B3440)));
      c.drawCircle(const Offset(cx + 5, 119), 1.3, _f(const Color(0xFF2B3440)));
      c.drawArc(Rect.fromCenter(center: const Offset(cx, 124), width: 8, height: 5), 0.2, math.pi - 0.4, false,
          _s(const Color(0xFF8A5A44), 1.1));
      c.restore();
    });
  }

  // ------------------------------------------------------------- ambulance
  void _drawAmbulance(Canvas c) {
    final t = _w(3.6, 4.5, Curves.easeOutCubic);
    if (t <= 0) return;
    _alpha(c, t, () {
      c.save();
      c.translate(120 * (1 - t), 0);

      final body = RRect.fromLTRBR(232, 212, 300, 256, const Radius.circular(6));
      c.drawRRect(body, _f(Colors.white));
      c.drawRRect(body, _s(_outline, 1.2));
      final cab = Path()
        ..moveTo(300, 226)
        ..lineTo(316, 226)
        ..quadraticBezierTo(326, 230, 326, 244)
        ..lineTo(326, 256)
        ..lineTo(300, 256)
        ..close();
      c.drawPath(cab, _f(Colors.white));
      c.drawPath(cab, _s(_outline, 1.2));
      c.drawRRect(RRect.fromLTRBR(304, 230, 318, 242, const Radius.circular(3)), _f(const Color(0xFFCFE6F7)));
      c.drawRect(const Rect.fromLTWH(232, 240, 94, 5), _f(_coral));
      c.drawRect(const Rect.fromLTWH(255, 218, 6, 16), _f(_coral));
      c.drawRect(const Rect.fromLTWH(250, 223, 16, 6), _f(_coral));
      final blink = 0.5 + 0.5 * math.sin(sec * 9);
      c.drawRRect(RRect.fromLTRBR(262, 205, 272, 212, const Radius.circular(2)), _f(_blue.withAlpha((120 + 135 * blink).round())));
      for (final x in const [254.0, 310.0]) {
        c.drawCircle(Offset(x, 257), 8.5, _f(_dark));
        c.drawCircle(Offset(x, 257), 3.5, _f(const Color(0xFFDDE6EE)));
      }
      c.restore();
    });
  }

  // ------------------------------------------------------ big drop-pin
  void _drawPin(Canvas c) {
    final t = _w(3.9, 4.6, Curves.easeOutBack);
    if (t <= 0) return;
    final bob = t >= 1 ? math.sin(sec * 3) * 2 : 0.0;
    _alpha(c, (t * 2).clamp(0.0, 1.0), () {
      _scaleAt(c, const Offset(268, 196), t, () {
        c.save();
        c.translate(0, bob);
        final pin = Path()
          ..addOval(Rect.fromCircle(center: const Offset(268, 168), radius: 15))
          ..moveTo(256, 177)
          ..lineTo(280, 177)
          ..lineTo(268, 197)
          ..close();
        c.drawPath(pin, _f(_coral));
        c.drawCircle(const Offset(268, 168), 6.5, _f(Colors.white));
        c.restore();
        // ground ring under the pin tip
        c.drawOval(Rect.fromCenter(center: const Offset(268, 199), width: 16, height: 4), _f(_coral.withAlpha(50)));
      });
    });
  }

  // ------------------------------------------------------------ eye bubble
  void _drawEyeBubble(Canvas c) {
    final t = _w(3.5, 4.1, Curves.easeOutBack);
    if (t <= 0) return;
    final dy = math.sin(sec * 2) * 2.5;
    _alpha(c, (t * 2).clamp(0.0, 1.0), () {
      _scaleAt(c, const Offset(150, 52), t, () {
        c.save();
        c.translate(0, dy);
        c.drawCircle(const Offset(150, 52), 17, _f(const Color(0xFFE3F1FC)));
        c.drawCircle(const Offset(150, 52), 17, _s(_blue, 1.4));
        final eye = Path()
          ..moveTo(138, 52)
          ..quadraticBezierTo(150, 41, 162, 52)
          ..quadraticBezierTo(150, 63, 138, 52);
        c.drawPath(eye, _s(_blue, 1.6));
        c.drawCircle(const Offset(150, 52), 4.4, _f(_blue));
        c.drawCircle(const Offset(150, 52), 1.7, _f(const Color(0xFF1E3248)));
        c.drawCircle(const Offset(151.6, 50.4), 1, _f(Colors.white));
        c.restore();
      });
    });
  }

  @override
  bool shouldRepaint(SplashScenePainter old) => old.sec != sec;
}
