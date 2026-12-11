import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';
import 'package:glance_app/features/auth/presentation/widgets/otp_input.dart';
import 'package:glance_app/features/auth/presentation/widgets/password_strength_indicator.dart';
import 'package:glance_app/features/auth/presentation/widgets/resend_timer_button.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/password_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Forgot password, step 2.
/// 1) type the 6-digit code -> cubes snap into one cube and wait,
/// 2) the new-password fields slide in,
/// 3) "Reset password" sends code + password; the server's answer turns the
///    cube green (success) or red (wrong / expired code).
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key, required this.email, required this.onReset, this.auth});

  final String email;

  /// Only for tests: a fake API.
  final AuthRemoteDataSource? auth;

  /// Called after the server accepted the new password (go to Login).
  final VoidCallback onReset;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final AuthRemoteDataSource _auth = widget.auth ?? AuthRemoteDataSource();
  final _otp = OtpCubeController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  String _code = '';
  bool _codeReady = false;
  bool _saving = false;

  @override
  void dispose() {
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  static bool isPasswordError(ApiException e) => ResetPasswordPageErrors.isPasswordError(e);
  static bool isCodeError(ApiException e) => ResetPasswordPageErrors.isCodeError(e);

  Future<void> _reset() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await _auth.resetPassword(email: widget.email, code: _code, newPassword: _new.text);
      if (!mounted) return;
      await _otp.showSuccess(message: 'Password reset. You\'re all set.');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (mounted) widget.onReset();
      return;
    } on ApiException catch (e) {
      if (!mounted) return;
      if (isPasswordError(e)) {
        // e.g. "New password must be different from your old password."
        AppSnackbar.show(context, e.message);
      } else if (isCodeError(e)) {
        setState(() => _codeReady = false); // password fields slide away
        await _otp.showError(message: e.message);
      } else {
        AppSnackbar.show(context, e.message);
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<bool> _resend() async {
    try {
      await _auth.forgotPassword(email: widget.email);
      if (mounted) AppSnackbar.show(context, 'Code sent again');
      return true;
    } on ApiException catch (e) {
      if (mounted) AppSnackbar.show(context, e.message);
      return false;
    }
  }

  Widget _passwordSection() {
    return Padding(
      key: const ValueKey('pw'),
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        children: [
          PasswordField(
            controller: _new,
            label: 'New password',
            hint: 'Create a new password',
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
            enabled: !_saving,
            validator: Validators.newPassword,
          ),
          PasswordStrengthIndicator(controller: _new),
          const SizedBox(height: 16),
          PasswordField(
            controller: _confirm,
            label: 'Confirm new password',
            hint: 'Re-enter the new password',
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            enabled: !_saving,
            onFieldSubmitted: (_) => _reset(),
            validator: (v) => Validators.confirmPassword(v, _new.text),
          ),
          const SizedBox(height: 26),
          PrimaryButton(label: 'Reset password', isLoading: _saving, onPressed: _reset),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _saving
                ? null
                : () {
                    setState(() => _codeReady = false);
                    _otp.clear();
                  },
            child: const Text('Re-enter code'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
            children: [
              const SizedBox(height: 8),
              const Text('Enter the code',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              Text(
                'We sent a 6-digit code to\n${widget.email}\nIt expires in 10 minutes.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              OtpCubeInput(
                controller: _otp,
                pendingLabel: 'Code entered. Now choose a new password.',
                onCompleted: (code) => setState(() {
                  _code = code;
                  _codeReady = true;
                }),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  child: _codeReady ? _passwordSection() : const SizedBox(key: ValueKey('none'), width: double.infinity),
                ),
              ),
              if (!_codeReady) ...[
                const SizedBox(height: 14),
                ResendTimerButton(onResend: _resend),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Classifies a failed POST /auth/reset-password.
class ResetPasswordPageErrors {
  ResetPasswordPageErrors._();

  /// The server rejected the NEW PASSWORD, not the code (FR-1.13, FR-1.14):
  /// `detail.code` is `same_password` / `weak_password`, or FastAPI's 422
  /// field-validation list. The code stays valid, so keep the fields open.
  static bool isPasswordError(ApiException e) {
    final code = e.details?['code'];
    if (code == 'same_password' || code == 'weak_password') return true;
    return e.statusCode == 422 && e.details == null;
  }

  /// Wrong / expired / used-up code = any other 4xx except 429 (rate limit).
  static bool isCodeError(ApiException e) {
    final s = e.statusCode;
    return s != null && s < 500 && s != 429 && !isPasswordError(e);
  }
}
