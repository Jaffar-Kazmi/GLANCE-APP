import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/auth/presentation/widgets/splash_scene_painter.dart';

/// Splash that plays ON TOP of [child] (the onboarding page). There is no route
/// change: when the animation ends the splash zooms/fades away and the
/// onboarding page underneath is revealed.
///
/// Timeline (seconds):
///  0.3-4.6  medical scene builds piece by piece (see [SplashScenePainter])
///  3.4-4.5  "GLANCE" letters drop in one by one
///  4.4-5.0  tagline fades in
///  5.4-6.3  splash zooms + fades out, onboarding settles in underneath
class SplashPage extends StatefulWidget {
  const SplashPage({super.key, required this.child});

  /// The page revealed when the splash is finished (onboarding).
  final Widget child;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  static const double _total = 7.3; // seconds
  static const double _exitAt = 6.4;
  static const String _name = 'GLANCE';
  static const String _tagline = 'Screening, in a glance.';

  late final AnimationController _c;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: (_total * 1000).round()))
      ..addListener(() {
        if (!_done && _c.value >= 1) setState(() => _done = true);
      })
      ..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _w(double a, double b, [Curve curve = Curves.easeOut]) {
    final t = (_c.value * _total - a) / (b - a);
    return curve.transform(t.clamp(0.0, 1.0));
  }

  Widget _letter(int i) {
    final t = _w(3.4 + i * 0.09, 3.95 + i * 0.09, Curves.easeOutBack);
    return Opacity(
      opacity: (t * 1.6).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, -34 * (1 - t)),
        child: Text(
          _name[i],
          style: const TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.w800,
            letterSpacing: 3,
            color: AppColors.primaryDeep,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // onboarding waits underneath and settles in while the splash leaves
        AnimatedBuilder(
          animation: _c,
          child: widget.child,
          builder: (context, child) {
            final exit = _w(_exitAt, _total, Curves.easeOutCubic);
            return Transform.scale(scale: 1.05 - 0.05 * exit, child: child);
          },
        ),
        if (!_done)
          Positioned.fill(
            child: AbsorbPointer(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => _overlay(context),
              ),
            ),
          ),
      ],
    );
  }

  Widget _overlay(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final sceneW = math.min(size.width - 24, 400.0);
    final sceneH = sceneW * SplashScenePainter.box.height / SplashScenePainter.box.width;
    final sec = _c.value * _total;
    final exit = _w(_exitAt, _total, Curves.easeInCubic);

    return Opacity(
      opacity: 1 - exit,
      child: Transform.scale(
        scale: 1 + 0.08 * exit,
        child: Material(
          color: Colors.white,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.white, Color(0xFFF1F6FA)],
                stops: [0, 0.6, 1],
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: sceneW,
                    height: sceneH,
                    child: CustomPaint(painter: SplashScenePainter(sec: sec)),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (var i = 0; i < _name.length; i++) _letter(i)],
                  ),
                  const SizedBox(height: 4),
                  Opacity(
                    opacity: _w(4.4, 5.0),
                    child: const Text(
                      _tagline,
                      style: TextStyle(
                        fontSize: 13.5,
                        letterSpacing: 0.4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
