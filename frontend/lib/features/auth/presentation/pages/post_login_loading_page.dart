import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/intro_gate.dart';
import 'package:glance_app/features/auth/presentation/widgets/glance_body_painter.dart';
import 'package:glance_app/features/home/presentation/pages/main_shell_page.dart';

/// Shown right after a successful sign in. Timeline (seconds):
///  0.3-3.0  body line-art draws itself with lightning sparks
///  1.6-2.6  "GLANCE" types out, tagline fades in
///  0.8-4.4  loading bar fills
///  3.0-4.5  anatomy glow fills the body, orange hot spots appear
///  4.5-5.6  text fades, background melts away and the body flies to the
///           top-right of the dashboard and stays there
/// The dashboard is built underneath from the start, so the hand-off is seamless.
class PostLoginLoadingPage extends StatefulWidget {
  const PostLoginLoadingPage({super.key});

  @override
  State<PostLoginLoadingPage> createState() => _PostLoginLoadingPageState();
}

class _PostLoginLoadingPageState extends State<PostLoginLoadingPage> with TickerProviderStateMixin {
  static const double _total = 5.6;
  static const double _flyAt = 4.5;
  static const String _name = 'GLANCE';
  static const String _tagline = 'LOOK  ·  DETECT  ·  CARE';

  late final AnimationController _c;
  late final AnimationController _pulse;
  bool _done = false;
  bool _flying = false;

  @override
  void initState() {
    super.initState();
    IntroGate.stage.value = 0;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat(reverse: true);
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: (_total * 1000).round()))
      ..addListener(_tick)
      ..forward();
  }

  void _tick() {
    final sec = _c.value * _total;
    if (!_flying && sec >= _flyAt) {
      _flying = true;
      IntroGate.stage.value = 1;
    }
    if (!_done && _c.value >= 1) {
      _done = true;
      IntroGate.stage.value = 2;
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      setState(() {}); // removes the overlay
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _pulse.dispose();
    super.dispose();
  }

  double _w(double a, double b, [Curve curve = Curves.easeOut]) {
    final t = (_c.value * _total - a) / (b - a);
    return curve.transform(t.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _done,
      child: Stack(
        children: [
          const MainShellPage(), // dashboard waits underneath
          if (!_done) Positioned.fill(child: _overlay(context)),
        ],
      ),
    );
  }

  Widget _overlay(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;

    final bodyW = math.min(size.width * 0.78, math.min(size.height * 0.42, 330.0));
    final bodyH = bodyW * GlanceBody.box.height / GlanceBody.box.width;
    final start = Rect.fromLTWH((size.width - bodyW) / 2, size.height * 0.15, bodyW, bodyH);
    final end = GlanceBody.headerRect(size, media.padding.top);

    return AnimatedBuilder(
      animation: Listenable.merge([_c, _pulse]),
      builder: (context, _) {
        final sec = _c.value * _total;
        final fly = _w(4.6, 5.55, Curves.easeInOutCubic);
        final bg = 1 - _w(4.7, 5.4);
        final textOpacity = 1 - _w(4.5, 4.8);
        final typed = (_w(1.6, 2.6, Curves.linear) * _name.length).ceil();
        final bar = _w(0.8, 4.4, Curves.easeInOut);
        final rect = Rect.lerp(start, end, fly)!;
        final status = sec < 2.6 ? 'Signing you in…' : (sec < 4.0 ? 'Preparing screening tools…' : 'Almost ready…');

        return Stack(
          children: [
            // soft light-blue background
            Positioned.fill(
              child: Opacity(
                opacity: bg,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFE6F0F9), Color(0xFFF3F8FC)],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: bg * _w(0.0, 0.8),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(0, -0.35),
                      radius: 0.8,
                      colors: [Color(0x403D8FE8), Color(0x00F3F8FC)],
                    ),
                  ),
                ),
              ),
            ),

            // the body
            Positioned.fromRect(
              rect: rect,
              child: CustomPaint(
                painter: GlanceBodyPainter(
                  draw: ((sec - 0.3) / 2.7).clamp(0.0, 1.0),
                  fill: _w(3.0, 4.1),
                  spots: _w(3.8, 4.5),
                  pulse: Curves.easeInOut.transform(_pulse.value),
                  time: sec,
                  line: Color.lerp(const Color(0xFF2E86E0), const Color(0xFF8CC4F5), fly)!,
                  glow: Color.lerp(const Color(0xFF3D8FE8), const Color(0xFF4DA3FF), fly)!,
                ),
              ),
            ),

            // name, tagline, loading bar
            Positioned(
              left: 0,
              right: 0,
              top: start.bottom - 14,
              child: Opacity(
                opacity: textOpacity,
                child: Column(
                  children: [
                    SizedBox(
                      height: 50,
                      child: Text(
                        _name.substring(0, typed),
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 7,
                          color: AppColors.primaryDeep,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Opacity(
                      opacity: _w(2.4, 3.0),
                      child: const Text(
                        _tagline,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 3,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: 120,
                      height: 3,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withAlpha(30),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: bar,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF2E86E0),
                            borderRadius: BorderRadius.circular(3),
                            boxShadow: [BoxShadow(color: const Color(0xFF2E86E0).withAlpha(120), blurRadius: 6)],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      status,
                      style: const TextStyle(fontSize: 12, color: AppColors.textHint, letterSpacing: 0.3),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
