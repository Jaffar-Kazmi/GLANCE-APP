import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/auth/presentation/widgets/onboarding_painters.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';
import 'package:glance_app/shared/widgets/secondary_button.dart';

/// First screen of the app.
///
/// 1. Splash: "A new era of health is here." with a glass dome. Press = neon ring.
/// 2. Swipe up: the dome rises and shrinks into a small glass orb and the
///    welcome content appears.
/// 3. The orb fountains health bubbles. Drag the orb: it acts as a magnifier.
///    Drag it far down (or swipe down) to go back to the splash.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.onLogin, this.onSignup});

  final VoidCallback? onLogin;
  final VoidCallback? onSignup;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  final BubbleField _bubbles = BubbleField();
  final OrbModel _orb = OrbModel();

  Duration _last = Duration.zero;
  Size _size = Size.zero;

  // reveal progress: 0 = splash, 1 = welcome
  double _k = 0;
  double _kv = 0;
  double _kTarget = 0;

  bool _pressing = false;
  double _press = 0;

  bool _coverDrag = false;
  bool _orbDrag = false;
  Offset _grab = Offset.zero;
  Offset _orbOff = Offset.zero;
  Offset _orbVel = Offset.zero;

  double get _homeY => _size.height * 0.27;
  Offset get _home => Offset(_size.width / 2, _homeY);
  bool get _atHome => _kTarget == 1 && _k > 0.9;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _bubbles.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final double dt =
        ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 30).toDouble();
    _last = elapsed;
    if (_size.isEmpty) return;

    if (!_coverDrag) {
      _kv += ((_kTarget - _k) * 170 - _kv * 20) * dt;
      _k += _kv * dt;
      if ((_k - _kTarget).abs() < 0.0005 && _kv.abs() < 0.01) {
        _k = _kTarget;
        _kv = 0;
      }
    }

    _press += ((_pressing ? 1.0 : 0.0) - _press) * (1 - math.exp(-dt * 10));

    if (!_orbDrag) {
      _orbVel += (-_orbOff * 160 - _orbVel * 16) * dt;
      _orbOff += _orbVel * dt;
    }

    _updateOrbModel();
    _bubbles.update(
      dt: dt,
      size: _size,
      home: _home,
      homeR: 30,
      orbCenter: _orb.center,
      open: _atHome,
    );
    _frame.value++;
  }

  void _updateOrbModel() {
    final double w = _size.width;
    final double h = _size.height;
    final double domeR = w * 0.62;
    final Offset domeC = Offset(w / 2, h * 0.86 + domeR);
    final double kc = _k.clamp(-0.05, 1.25).toDouble();
    final double kr = _k.clamp(0.0, 1.0).toDouble();
    final double homeR = 30 + 16 * _press;

    _orb.center = Offset.lerp(domeC, _home, kc)! + _orbOff * kr;
    _orb.radius =
        domeR + (homeR - domeR) * math.pow(kr, 0.55).toDouble();
    _orb.press = _press;
    _orb.k = _k;
  }

  // ───────────── gestures ─────────────

  void _onPanDown(DragDownDetails d) {
    if (_atHome) {
      final bool near =
          (d.localPosition - _orb.center).distance < _orb.radius + 90;
      _pressing = near;
    } else {
      _pressing = true;
    }
  }

  void _onPanStart(DragStartDetails d) {
    if (_atHome) {
      if ((d.localPosition - _orb.center).distance < _orb.radius + 90) {
        _orbDrag = true;
        _orbVel = Offset.zero;
        _grab = d.localPosition - (_home + _orbOff);
      }
    } else {
      _coverDrag = true;
      _kv = 0;
    }
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_coverDrag) {
      _k = (_k - d.delta.dy / (_size.height * 0.55)).clamp(-0.05, 1.0).toDouble();
    } else if (_orbDrag) {
      final Offset o = d.localPosition - _grab - _home;
      _orbOff = Offset(
        o.dx.clamp(-_size.width * 0.45, _size.width * 0.45).toDouble(),
        o.dy.clamp(-_size.height * 0.2, _size.height * 0.55).toDouble(),
      );
    }
  }

  void _onPanEnd(DragEndDetails d) {
    final double vy = d.velocity.pixelsPerSecond.dy;
    if (_coverDrag) {
      _coverDrag = false;
      _kTarget = (_k > 0.4 || vy < -700) ? 1 : 0;
      _kv = (-vy / (_size.height * 0.55)).clamp(-4.0, 4.0).toDouble();
    } else if (_orbDrag) {
      _orbDrag = false;
      if (_orbOff.dy > _size.height * 0.22 || (vy > 1200 && _orbOff.dy > 40)) {
        _kTarget = 0; // swipe the orb down => back to splash
        _kv = 0;
      }
    }
    _pressing = false;
  }

  void _onPanCancel() {
    if (_coverDrag) {
      _coverDrag = false;
      _kTarget = _k > 0.5 ? 1 : 0;
    }
    _orbDrag = false;
    _pressing = false;
  }

  // ───────────── build ─────────────

  @override
  Widget build(BuildContext context) {
    final Size size = MediaQuery.of(context).size;
    _size = size;
    if (MediaQuery.of(context).disableAnimations && _k == 0 && _kTarget == 0) {
      // reduce-motion: skip the splash gesture, show welcome directly
      _kTarget = 1;
      _k = 1;
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.mist,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: _onPanDown,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          onPanCancel: _onPanCancel,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // background
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFE6EEF4), AppColors.mist, Color(0xFFFFFFFF)],
                    stops: [0.0, 0.5, 1.0],
                  ),
                ),
              ),

              // bubble fountain
              IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: BubblesPainter(_bubbles),
                ),
              ),

              // welcome content (fades in as the dome rises)
              AnimatedBuilder(
                animation: _frame,
                child: _buildWelcome(size),
                builder: (context, child) {
                  final double kr = _k.clamp(0.0, 1.0).toDouble();
                  final double a = ((kr - 0.45) / 0.5).clamp(0.0, 1.0).toDouble();
                  return IgnorePointer(
                    ignoring: _k < 0.92,
                    child: Opacity(
                      opacity: a,
                      child: Transform.translate(
                        offset: Offset(0, (1 - kr) * 30),
                        child: child,
                      ),
                    ),
                  );
                },
              ),

              // splash text
              AnimatedBuilder(
                animation: _frame,
                child: _buildSplashText(size),
                builder: (context, child) {
                  final double a =
                      (1 - _k.clamp(0.0, 1.0).toDouble() * 2.4).clamp(0.0, 1.0).toDouble();
                  return IgnorePointer(child: Opacity(opacity: a, child: child));
                },
              ),

              // magnifier lens (only when the orb is being held at home)
              AnimatedBuilder(
                animation: _frame,
                builder: (context, _) {
                  final double lens =
                      (_press * ((_k - 0.9) / 0.1).clamp(0.0, 1.0)).toDouble();
                  if (lens < 0.03) return const SizedBox.shrink();
                  final double d = _orb.radius * 2 * 0.96;
                  return Stack(
                    children: [
                      Positioned(
                        left: _orb.center.dx - d / 2,
                        top: _orb.center.dy - d / 2,
                        child: IgnorePointer(
                          child: RawMagnifier(
                            size: Size(d, d),
                            magnificationScale: 1.0 + 0.7 * lens,
                            decoration: const MagnifierDecoration(
                              shape: CircleBorder(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              // glass orb / dome (always on top)
              IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: GlassOrbPainter(_orb, _frame),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSplashText(Size size) {
    return Stack(
      children: [
        Positioned(
          left: 32,
          right: 32,
          top: size.height * 0.40,
          child: const Text(
            'A new era of\nhealth is here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              height: 1.3,
              fontWeight: FontWeight.w400,
              color: AppColors.primaryDeep,
              letterSpacing: -0.3,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: size.height * 0.07,
          child: const Text(
            'Swipe up to enter',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              color: AppColors.textSecondary,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWelcome(Size size) {
    final double contentW = math.min(size.width - 48, 420.0);
    return Padding(
      padding: EdgeInsets.only(top: _homeY + 30 + 26),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
          child: Column(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(width: contentW, child: _topBlock()),
                  ),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: contentW),
                  child: _bottomBlock(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBlock() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(190),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded, size: 12, color: AppColors.primary),
              SizedBox(width: 6),
              Text(
                'AI HEALTH SCREENING',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Image.asset(
          'assets/images/glance_logo.png',
          width: 250,
          fit: BoxFit.contain,
          semanticLabel: 'GLANCE logo',
        ),
        const SizedBox(height: 14),
        const Text(
          'Your health, at a glance.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Capture your eyes, nails, tongue and palm.\n'
          'Get clear, non-invasive insights in minutes.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14.5,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          runSpacing: 8,
          children: [
            _TrustChip(icon: Icons.lock_rounded, label: 'Private & secure'),
            _TrustChip(icon: Icons.verified_rounded, label: 'Clinician-informed'),
            _TrustChip(icon: Icons.healing_rounded, label: 'No blood draw'),
          ],
        ),
      ],
    );
  }

  Widget _bottomBlock() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(
          label: 'Sign in',
          onPressed: widget.onLogin,
        ),
        const SizedBox(height: 12),
        SecondaryButton(
          label: 'Create account',
          onPressed: widget.onSignup,
        ),
        const SizedBox(height: 14),
        const Text(
          'GLANCE supports screening and does not replace\na clinician’s diagnosis.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _TrustChip extends StatelessWidget {
  const _TrustChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.primary),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
