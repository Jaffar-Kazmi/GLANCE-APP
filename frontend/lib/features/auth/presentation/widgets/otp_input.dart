import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/theme/app_colors.dart';

/// idle -> typing | pending -> code complete, waiting for the server |
/// success / error -> server answered.
enum OtpPhase { idle, pending, success, error }

/// Lets the page drive the animation once the server has answered.
class OtpCubeController {
  _OtpCubeInputState? _state;

  String get code => _state?._input.text ?? '';

  /// Cubes turn green and a check mark draws itself.
  Future<void> showSuccess({String? message}) async => _state?._showSuccess(message);

  /// Cube turns red, the card shakes, then the cubes burst back out and the
  /// code is cleared so the user can type again.
  Future<void> showError({String? message}) async => _state?._showError(message);

  /// Not the code's fault (no internet, server down): cubes fly back out but
  /// the typed digits stay.
  Future<void> release() async => _state?._release();

  /// Wipe the digits and start over.
  void clear() => _state?._clear();
}

/// 6-digit code input with six glass cubes (one per digit). Typing locks a
/// digit into a cube; the 6th digit makes the cubes spin and snap into one
/// big cube that spins while the code is being checked.
class OtpCubeInput extends StatefulWidget {
  const OtpCubeInput({
    super.key,
    required this.controller,
    required this.onCompleted,
    this.onChanged,
    this.pendingLabel = 'Verifying…',
    this.hint = 'Enter the 6-digit code',
    this.autofocus = true,
  });

  final OtpCubeController controller;

  /// Called once, as soon as the 6th digit is typed.
  final ValueChanged<String> onCompleted;
  final ValueChanged<String>? onChanged;
  final String pendingLabel;
  final String hint;
  final bool autofocus;

  @override
  State<OtpCubeInput> createState() => _OtpCubeInputState();
}

class _OtpCubeInputState extends State<OtpCubeInput> with TickerProviderStateMixin {
  static const int _len = 6;

  final _input = TextEditingController();
  final _focus = FocusNode();

  late final AnimationController _idle; // slow endless drift of the cubes
  late final AnimationController _spin; // fast spin of the big cube while checking
  late final AnimationController _merge; // 0 = cubes in a ring, 1 = one big cube
  late final AnimationController _result; // 0 -> 1 success / error mark
  late final AnimationController _shake;
  late final List<AnimationController> _lit; // one per cube: digit locked in

  OtpPhase _phase = OtpPhase.idle;
  Color _resultColor = AppColors.riskLow;
  String _paintDigits = '';
  String? _errorText;
  String? _doneText;
  int _prevLen = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
    _idle = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
    _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
    _merge = AnimationController(vsync: this, duration: const Duration(milliseconds: 1150));
    _result = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
    _lit = List.generate(
      _len,
      (_) => AnimationController(vsync: this, duration: const Duration(milliseconds: 520)),
    );
    _input.addListener(_onText);
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant OtpCubeInput old) {
    super.didUpdateWidget(old);
    widget.controller._state = this;
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    _input.dispose();
    _focus.dispose();
    for (final c in [_idle, _spin, _merge, _result, _shake, ..._lit]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- typing

  void _onText() {
    if (_phase != OtpPhase.idle) return;
    final text = _input.text;
    if (text.isNotEmpty) _paintDigits = text;
    for (var i = 0; i < _len; i++) {
      if (i < text.length) {
        _lit[i].forward();
      } else {
        _lit[i].reverse();
      }
    }
    if (text.length > _prevLen) HapticFeedback.selectionClick();
    _prevLen = text.length;
    if (text.isNotEmpty) _errorText = null;
    widget.onChanged?.call(text);
    setState(() {});
    if (text.length == _len) _complete(text);
  }

  void _openKeyboard() {
    if (_phase != OtpPhase.idle) return;
    if (_focus.hasFocus) {
      // The keyboard can be closed (back button, a visit to the mail app) while
      // the field keeps its focus. requestFocus() does nothing then.
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _focus.requestFocus();
    }
  }

  void _complete(String code) {
    _phase = OtpPhase.pending;
    _focus.unfocus();
    setState(() {});
    _merge.forward().then((_) {
      if (mounted && _phase == OtpPhase.pending) HapticFeedback.mediumImpact();
    }).catchError((_) {});
    widget.onCompleted(code);
  }

  // ---------------------------------------------------- driven by the page

  Future<bool> _finishMerge() async {
    try {
      await _merge.forward();
      return mounted;
    } catch (_) {
      return false; // disposed while animating
    }
  }

  Future<void> _showSuccess(String? message) async {
    if (!await _finishMerge()) return;
    _resultColor = AppColors.riskLow;
    _doneText = message ?? 'Verified. You\'re all set.';
    setState(() => _phase = OtpPhase.success);
    HapticFeedback.lightImpact();
    _result.forward(from: 0);
  }

  Future<void> _showError(String? message) async {
    if (!await _finishMerge()) return;
    _resultColor = AppColors.error;
    _errorText = message ?? 'That code isn\'t right. Please try again.';
    setState(() => _phase = OtpPhase.error);
    HapticFeedback.heavyImpact();
    _result.forward(from: 0);
    _shake.forward(from: 0);

    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    // Cubes burst back out, digits cleared, ready for another try.
    _phase = OtpPhase.idle;
    _prevLen = 0;
    _input.clear(); // listener resets the cube "lit" state
    _result.reverse();
    _merge.reverse();
    _focus.requestFocus();
    setState(() {});
  }

  Future<void> _release() async {
    if (!mounted) return;
    _phase = OtpPhase.idle;
    _result.reverse();
    _merge.reverse();
    setState(() {});
  }

  void _clear() {
    if (!mounted) return;
    _phase = OtpPhase.idle;
    _prevLen = 0;
    _errorText = null;
    _input.clear();
    _result.reverse();
    _merge.reverse();
    _focus.requestFocus();
    setState(() {});
  }

  // ----------------------------------------------------------------- build

  Color get _boxAccent {
    switch (_phase) {
      case OtpPhase.success:
        return AppColors.riskLow;
      case OtpPhase.error:
        return AppColors.error;
      default:
        return AppColors.primary;
    }
  }

  Widget _statusLine() {
    String? text;
    Color color = AppColors.textSecondary;
    switch (_phase) {
      case OtpPhase.pending:
        text = widget.pendingLabel;
        break;
      case OtpPhase.success:
        text = _doneText;
        color = AppColors.riskLow;
        break;
      case OtpPhase.error:
        text = _errorText;
        color = AppColors.error;
        break;
      case OtpPhase.idle:
        if (_errorText != null) {
          text = _errorText;
          color = AppColors.error;
        } else {
          text = widget.hint;
          color = AppColors.textHint;
        }
        break;
    }
    return SizedBox(
      height: 40,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: Text(
          text ?? '',
          key: ValueKey('$_phase$text'),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color, height: 1.3),
        ),
      ),
    );
  }

  Widget _boxes() {
    final text = _input.text;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _openKeyboard,
      child: Stack(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(_len, (i) {
              final filled = i < text.length;
              final active = _phase == OtpPhase.idle && _focus.hasFocus && i == text.length;
              final accent = _boxAccent;
              final marked = _phase == OtpPhase.success || _phase == OtpPhase.error;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                width: 42,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  color: marked
                      ? accent.withAlpha(22)
                      : filled
                          ? AppColors.primary.withAlpha(16)
                          : AppColors.fieldFill,
                  border: Border.all(
                    color: marked
                        ? accent
                        : active
                            ? AppColors.primary
                            : filled
                                ? AppColors.primary.withAlpha(110)
                                : AppColors.border,
                    width: active || marked ? 1.8 : 1.2,
                  ),
                  boxShadow: active
                      ? [BoxShadow(color: AppColors.primary.withAlpha(60), blurRadius: 12, spreadRadius: 1)]
                      : const [],
                ),
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  scale: filled ? 1 : 0.4,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: filled ? 1 : 0,
                    child: Text(
                      filled ? text[i] : '',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: marked ? accent : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          // Real input: tiny + invisible, the boxes above just display it.
          Positioned(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _input,
                focusNode: _focus,
                autofocus: widget.autofocus,
                readOnly: _phase != OtpPhase.idle,
                showCursor: false,
                enableInteractiveSelection: false,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(_len),
                ],
                style: const TextStyle(fontSize: 1),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final t = _shake.value;
        final dx = _shake.isAnimating ? math.sin(t * math.pi * 7) * (1 - t) * 10 : 0.0;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white.withAlpha(240), Colors.white.withAlpha(175)],
          ),
          border: Border.all(color: Colors.white, width: 1.2),
          boxShadow: [
            BoxShadow(color: AppColors.primaryDeep.withAlpha(34), blurRadius: 34, offset: const Offset(0, 16)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([_idle, _spin, _merge, _result, ..._lit]),
                builder: (context, _) => CustomPaint(
                  size: const Size(double.infinity, 230),
                  painter: _CubeStagePainter(
                    idle: _idle.value,
                    spin: _spin.value,
                    merge: _merge.value,
                    result: _result.value,
                    resultColor: _resultColor,
                    isError: _resultColor == AppColors.error,
                    lit: [for (final c in _lit) c.value],
                    digits: _paintDigits,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _boxes(),
            const SizedBox(height: 10),
            _statusLine(),
          ],
        ),
      ),
    );
  }
}

// ======================================================================
// Painter: 6 small cubes on a ring + 1 big centre cube, pseudo-3D.
// ======================================================================

typedef _V3 = (double, double, double);

extension _Clamp01 on double {
  double get c01 => this < 0 ? 0.0 : (this > 1 ? 1.0 : this);
}

class _Face {
  const _Face(this.n, this.r, this.d);
  final _V3 n; // outward normal
  final _V3 r; // "right" along the face
  final _V3 d; // "down" along the face (d = n x r, so text is never mirrored)
}

const List<_Face> _faces = [
  _Face((0.0, 0.0, 1.0), (1.0, 0.0, 0.0), (0.0, 1.0, 0.0)),
  _Face((0.0, 0.0, -1.0), (-1.0, 0.0, 0.0), (0.0, 1.0, 0.0)),
  _Face((1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, 1.0, 0.0)),
  _Face((-1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, 1.0, 0.0)),
  _Face((0.0, 1.0, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, -1.0)),
  _Face((0.0, -1.0, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0)),
];

class _CubeStagePainter extends CustomPainter {
  _CubeStagePainter({
    required this.idle,
    required this.spin,
    required this.merge,
    required this.result,
    required this.resultColor,
    required this.isError,
    required this.lit,
    required this.digits,
  });

  final double idle, spin, merge, result;
  final Color resultColor;
  final bool isError;
  final List<double> lit;
  final String digits;

  static const Color _emptyGlass = Color(0xFFBCCBD9);
  static const Color _litGlass = Color(0xFF4F6A80);

  static Color _a(Color c, double o) => c.withAlpha((o.c01 * 255).round());

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final u = math.min(size.width, size.height * 1.15);
    final ringR = u * 0.33;
    final satSize = u * 0.165;
    final centerSize = u * 0.25;
    final t = idle * math.pi * 2;

    final centerColor = Color.lerp(AppColors.primary, resultColor, result)!;

    // soft light behind the whole scene
    final glowR = u * 0.5;
    canvas.drawCircle(
      c,
      glowR,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          glowR,
          [_a(centerColor, 0.10 + 0.20 * merge + 0.22 * result), _a(centerColor, 0)],
        ),
    );

    // six small cubes
    for (var i = 0; i < 6; i++) {
      final a = -math.pi / 2 + i * math.pi / 3;
      final p = Interval(i * 0.05, 0.62 + i * 0.05, curve: Curves.easeInOutCubic).transform(merge);
      final litv = lit[i];
      final ringPos = c + Offset(math.cos(a) * ringR * 1.18, math.sin(a) * ringR * 0.9 + math.sin(t + i * 1.3) * 3);
      final pos = Offset.lerp(ringPos, c, p)!;

      final pop = Curves.easeOutBack.transform(litv.c01);
      final scale = (0.92 + 0.12 * pop) * (1 - 0.45 * p);
      final opacity = 1 - ((p - 0.82) / 0.18).c01;
      if (opacity <= 0.01) continue;

      // free-floating spin when empty -> snaps to a calm front-facing pose when lit
      final ry = (t + i * 1.1) * (1 - litv) + 0.3 * math.sin(t * 3 + i) * litv + p * math.pi * 4;
      final rx = (0.5 + 0.25 * math.sin(t * 2 + i)) * (1 - litv) + 0.14 * math.sin(t * 2 + i) * litv;

      final digit = i < digits.length ? digits[i] : null;
      final digitOpacity = ((litv - 0.5) * 2).c01 * (1 - (p / 0.45).c01);

      _drawCube(
        canvas,
        pos,
        satSize * scale,
        rx,
        ry,
        Color.lerp(_emptyGlass, _litGlass, litv)!,
        glow: litv * (1 - p),
        digit: digit,
        digitOpacity: digitOpacity,
        opacity: opacity,
      );
    }

    // the big centre cube
    final pulse = 1 + 0.14 * math.sin(math.pi * ((merge - 0.7) / 0.3).c01);
    final bump = 1 + 0.12 * math.sin(math.pi * result.c01);
    final cs = centerSize * (0.78 + 0.22 * merge) * pulse * bump;
    final spinRy = (t * 2 + spin * math.pi * 2 * merge) % (math.pi * 2);
    final ry = spinRy * (1 - result) + 0.6 * result;
    final rx = (0.45 + 0.18 * math.sin(t * 2)) * (1 - result) + 0.5 * result;
    _drawCube(canvas, c, cs, rx, ry, centerColor, glow: 0.45 + 0.4 * merge + 0.3 * result);

    // success ripple + ring, check mark / cross
    if (result > 0) {
      final ripple = Curves.easeOut.transform(result);
      canvas.drawCircle(
        c,
        centerSize * (0.8 + 1.1 * ripple),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _a(resultColor, (1 - ripple) * 0.55),
      );
      canvas.drawCircle(
        c,
        centerSize * 0.98,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _a(resultColor, 0.35 * result),
      );
      _drawMark(canvas, c, centerSize, Curves.easeOut.transform(((result - 0.3) / 0.7).c01));
    }
  }

  void _drawMark(Canvas canvas, Offset c, double s, double progress) {
    if (progress <= 0) return;
    final path = Path();
    if (isError) {
      path
        ..moveTo(c.dx - s * 0.17, c.dy - s * 0.17)
        ..lineTo(c.dx + s * 0.17, c.dy + s * 0.17)
        ..moveTo(c.dx + s * 0.17, c.dy - s * 0.17)
        ..lineTo(c.dx - s * 0.17, c.dy + s * 0.17);
    } else {
      path
        ..moveTo(c.dx - s * 0.2, c.dy + s * 0.01)
        ..lineTo(c.dx - s * 0.05, c.dy + s * 0.16)
        ..lineTo(c.dx + s * 0.22, c.dy - s * 0.15);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * progress), paint);
    }
  }

  // ---- 3D helpers ------------------------------------------------------

  static _V3 _rot(_V3 v, double rx, double ry) {
    final (x, y, z) = v;
    final cy = math.cos(ry), sy = math.sin(ry);
    final x1 = x * cy + z * sy;
    final z1 = -x * sy + z * cy;
    final cx = math.cos(rx), sx = math.sin(rx);
    final y2 = y * cx + z1 * sx;
    final z2 = -y * sx + z1 * cx;
    return (x1, y2, z2);
  }

  static _V3 _add(_V3 a, _V3 b) => (a.$1 + b.$1, a.$2 + b.$2, a.$3 + b.$3);
  static _V3 _mul(_V3 a, double k) => (a.$1 * k, a.$2 * k, a.$3 * k);

  static Color _shade(Color base, double lightDot) {
    final s = 0.55 + 0.6 * lightDot.c01; // 0.55 .. 1.15
    final dark = Color.lerp(base, AppColors.primaryDeep, 0.45)!;
    return s >= 1 ? Color.lerp(base, Colors.white, (s - 1) * 1.6)! : Color.lerp(dark, base, s)!;
  }

  void _drawCube(
    Canvas canvas,
    Offset center,
    double size,
    double rx,
    double ry,
    Color base, {
    double glow = 0,
    String? digit,
    double digitOpacity = 0,
    double opacity = 1,
  }) {
    if (glow > 0.02 && opacity > 0.05) {
      canvas.drawCircle(
        center,
        size * 0.85,
        Paint()
          ..color = _a(base, 0.38 * glow * opacity)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.45),
      );
    }

    const persp = 3.2;
    Offset project(_V3 v) {
      final k = persp / (persp - v.$3);
      return center + Offset(v.$1, v.$2) * (size * k);
    }

    const light = (-0.35, -0.55, 0.76);
    _Face? front;
    double frontZ = 0;
    final drawn = <(_Face, double)>[];

    for (final f in _faces) {
      final n = _rot(f.n, rx, ry);
      if (n.$3 <= 0.02) continue; // back side
      drawn.add((f, n.$3));
      if (n.$3 > frontZ) {
        frontZ = n.$3;
        front = f;
      }
    }

    for (final (f, _) in drawn) {
      final n = _rot(f.n, rx, ry);
      final c0 = _add(_add(_mul(f.n, 0.5), _mul(f.r, -0.5)), _mul(f.d, -0.5));
      final c1 = _add(c0, f.r);
      final c2 = _add(c1, f.d);
      final c3 = _add(c0, f.d);
      final p0 = project(_rot(c0, rx, ry));
      final p1 = project(_rot(c1, rx, ry));
      final p2 = project(_rot(c2, rx, ry));
      final p3 = project(_rot(c3, rx, ry));

      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();

      final dot = n.$1 * light.$1 + n.$2 * light.$2 + n.$3 * light.$3;
      canvas.drawPath(path, Paint()..color = _a(_shade(base, dot), 0.93 * opacity));

      // glassy highlight
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            p0,
            p2,
            [_a(Colors.white, 0.34 * opacity), _a(Colors.white, 0.02 * opacity)],
          ),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeJoin = StrokeJoin.round
          ..color = _a(Colors.white, 0.6 * opacity),
      );

      if (digit != null && digitOpacity > 0.02 && identical(f, front)) {
        final ux = p1 - p0;
        final vx = p3 - p0;
        final tp = TextPainter(
          text: TextSpan(
            text: digit,
            style: TextStyle(
              fontSize: 58,
              fontWeight: FontWeight.w800,
              color: _a(Colors.white, digitOpacity * opacity),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.transform(Float64List.fromList([
          ux.dx / 100, ux.dy / 100, 0, 0, //
          vx.dx / 100, vx.dy / 100, 0, 0,
          0, 0, 1, 0,
          p0.dx, p0.dy, 0, 1,
        ]));
        tp.paint(canvas, Offset(50 - tp.width / 2, 50 - tp.height / 2));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CubeStagePainter old) => true;
}
