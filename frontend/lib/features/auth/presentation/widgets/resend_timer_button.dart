import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';

/// "Didn't receive the code?  Resend in 0:42". Counts down, then turns into a
/// tappable "Resend". [onResend] returns true when the code was sent, which
/// restarts the countdown.
class ResendTimerButton extends StatefulWidget {
  const ResendTimerButton({
    super.key,
    required this.onResend,
    this.seconds = 60,
  });

  final Future<bool> Function() onResend;
  final int seconds;

  @override
  State<ResendTimerButton> createState() => ResendTimerButtonState();
}

class ResendTimerButtonState extends State<ResendTimerButton> {
  Timer? _timer;
  late int _left = widget.seconds;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void restart() {
    _timer?.cancel();
    setState(() => _left = widget.seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_left <= 1) {
        t.cancel();
        setState(() => _left = 0);
      } else {
        setState(() => _left--);
      }
    });
  }

  Future<void> _tap() async {
    setState(() => _busy = true);
    final sent = await widget.onResend();
    if (!mounted) return;
    setState(() => _busy = false);
    if (sent) restart();
  }

  String get _timeText => '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final ready = _left == 0 && !_busy;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Didn\'t receive the code?',
          style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
        ),
        TextButton(
          onPressed: ready ? _tap : null,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 36),
            textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
          ),
          child: Text(_left == 0 ? 'Resend' : 'Resend in $_timeText'),
        ),
      ],
    );
  }
}
