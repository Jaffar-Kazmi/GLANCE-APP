import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/core/services/auth_session.dart';

/// Wraps the whole app. After 15 minutes without a touch it asks
/// "Session expiring, do you want to continue?" (FR-1.8). The access token
/// lives 15 minutes and is renewed with the refresh token, so "Continue" calls POST /auth/refresh.
class SessionGuard extends StatefulWidget {
  const SessionGuard({super.key, required this.navigatorKey, required this.child});
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<SessionGuard> createState() => _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard> {
  static const Duration _idleLimit = Duration(minutes: 15);

  Timer? _timer;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    AuthSession.I.addListener(_reset); // starts/stops with login/logout
  }

  @override
  void dispose() {
    AuthSession.I.removeListener(_reset);
    _timer?.cancel();
    super.dispose();
  }

  void _reset() {
    _timer?.cancel();
    if (!AuthSession.I.loggedIn || _dialogOpen) return;
    _timer = Timer(_idleLimit, _prompt);
  }

  Future<void> _prompt() async {
    if (!AuthSession.I.loggedIn) return;
    final ctx = widget.navigatorKey.currentState?.overlay?.context;
    if (ctx == null) {
      _reset();
      return;
    }
    _dialogOpen = true;
    final choice = await showDialog<bool>(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => const _TimeoutDialog(),
    );
    _dialogOpen = false;

    if (choice == true) {
      final ok = await DioClient.I.refreshSession();
      if (ok) {
        _reset();
      } else {
        await AuthSession.I.endSession(
          revoke: false,
          message: 'Session expired, please log in again.',
        );
      }
    } else if (choice == false) {
      await AuthSession.I.endSession(revoke: true, message: 'You have been logged out.');
    } else {
      // no answer: expire it
      await AuthSession.I.endSession(
        revoke: false,
        message: 'Session expired, please log in again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _reset(),
      onPointerUp: (_) => _reset(),
      child: widget.child,
    );
  }
}

class _TimeoutDialog extends StatefulWidget {
  const _TimeoutDialog();

  @override
  State<_TimeoutDialog> createState() => _TimeoutDialogState();
}

class _TimeoutDialogState extends State<_TimeoutDialog> {
  int _left = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_left <= 1) {
        t.cancel();
        Navigator.of(context).pop(); // null = no answer
      } else {
        setState(() => _left--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Session expiring'),
      content: Text('Session expiring, do you want to continue?\n\nYou will be logged out in $_left s.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Log out')),
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Continue')),
      ],
    );
  }
}
