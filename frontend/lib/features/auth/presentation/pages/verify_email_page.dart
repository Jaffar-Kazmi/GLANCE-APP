import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';
import 'package:glance_app/features/auth/presentation/widgets/otp_input.dart';
import 'package:glance_app/features/auth/presentation/widgets/resend_timer_button.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';

/// 6-digit e-mail verification (POST /auth/verify-email, /auth/resend-code).
/// Type the code -> cubes snap together -> green check -> Login.
class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({
    super.key,
    required this.email,
    required this.onVerified,
    this.sendCodeOnOpen = false,
    this.verifyCode,
    this.resendCode,
    this.title = 'Verify your account',
    this.auth,
  });

  final String email;

  /// Overrides the server call used to check the code. Default:
  /// POST /auth/verify-email. The Google flow passes
  /// POST /auth/google/verify instead (same screen, same rules).
  final Future<void> Function(String email, String code)? verifyCode;

  /// Overrides the "Resend" call. Default: POST /auth/resend-code.
  final Future<void> Function(String email)? resendCode;

  final String title;

  /// Only for tests: a fake API.
  final AuthRemoteDataSource? auth;

  /// Called after the server accepts the code (go to Login).
  final VoidCallback onVerified;

  /// true when we arrive from a login that said "e-mail not verified":
  /// no code was sent yet, so ask the server for one.
  final bool sendCodeOnOpen;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  late final AuthRemoteDataSource _auth = widget.auth ?? AuthRemoteDataSource();
  final _otp = OtpCubeController();

  @override
  void initState() {
    super.initState();
    if (widget.sendCodeOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resend(first: true));
    }
  }

  /// Wrong / expired code = the server answered with a 4xx (not 429).
  /// Anything else (no internet, 5xx, rate limit) is not the code's fault.
  bool _isCodeError(ApiException e) {
    final s = e.statusCode;
    return s != null && s < 500 && s != 429;
  }

  Future<void> _verify(String code) async {
    try {
      final verify = widget.verifyCode;
      if (verify != null) {
        await verify(widget.email, code);
      } else {
        await _auth.verifyEmail(email: widget.email, code: code);
      }
      if (!mounted) return;
      await _otp.showSuccess(message: 'Email verified. You\'re all set.');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (mounted) widget.onVerified();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_isCodeError(e)) {
        await _otp.showError(message: e.message);
      } else {
        await _otp.release();
        if (mounted) AppSnackbar.show(context, e.message);
      }
    }
  }

  Future<bool> _resend({bool first = false}) async {
    try {
      final resend = widget.resendCode;
      if (resend != null) {
        await resend(widget.email);
      } else {
        await _auth.resendCode(email: widget.email);
      }
      if (mounted) {
        AppSnackbar.show(context, first ? 'A new code was sent to ${widget.email}' : 'Code sent again');
      }
      return true;
    } on ApiException catch (e) {
      // e.g. HTTP 429 when the cooldown is still running on the server
      if (mounted) AppSnackbar.show(context, e.message);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify email'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          children: [
            const SizedBox(height: 8),
            Text(widget.title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
            const SizedBox(height: 8),
            Text(
              'Enter the 6-digit code we sent to\n${widget.email}\nIt expires in 10 minutes.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            OtpCubeInput(controller: _otp, onCompleted: _verify),
            const SizedBox(height: 14),
            ResendTimerButton(onResend: _resend),
          ],
        ),
      ),
    );
  }
}
