import 'package:flutter/material.dart';

/// A heartbeat (ECG) line that draws itself once from left to right.
/// Driven by [progress] (0 to 1).
class EcgLine extends StatelessWidget {
  const EcgLine({
    super.key,
    required this.progress,
    required this.baselineY,
    this.amplitude = 26,
  });

  final Animation<double> progress;
  final double baselineY;
  final double amplitude;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _EcgPainter(
        progress: progress,
        baselineY: baselineY,
        amplitude: amplitude,
      ),
    );
  }
}

class _EcgPainter extends CustomPainter {
  _EcgPainter({
    required this.progress,
    required this.baselineY,
    required this.amplitude,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final double baselineY;
  final double amplitude;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double y = baselineY;
    final double a = amplitude;

    final Path path = Path()
      ..moveTo(0, y)
      ..lineTo(w * 0.30, y)
      // P wave
      ..cubicTo(w * 0.32, y - a * 0.35, w * 0.36, y - a * 0.35, w * 0.38, y)
      ..lineTo(w * 0.41, y)
      // Q dip, R spike, S dip
      ..lineTo(w * 0.43, y + a * 0.25)
      ..lineTo(w * 0.47, y - a)
      ..lineTo(w * 0.51, y + a * 0.45)
      ..lineTo(w * 0.53, y)
      ..lineTo(w * 0.58, y)
      // T wave
      ..cubicTo(w * 0.62, y - a * 0.55, w * 0.68, y - a * 0.55, w * 0.72, y)
      ..lineTo(w, y);

    final metric = path.computeMetrics().first;
    final double t = progress.value.clamp(0.0, 1.0);
    final Path drawn = metric.extractPath(0, metric.length * t);

    final Paint line = Paint()
      ..color = Colors.white.withAlpha(95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(drawn, line);

    // Small bright dot at the tip while the line is drawing.
    if (t > 0 && t < 1) {
      final tangent = metric.getTangentForOffset(metric.length * t);
      if (tangent != null) {
        canvas.drawCircle(
          tangent.position,
          3.2,
          Paint()..color = Colors.white.withAlpha(230),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EcgPainter oldDelegate) {
    return oldDelegate.baselineY != baselineY ||
        oldDelegate.amplitude != amplitude;
  }
}
