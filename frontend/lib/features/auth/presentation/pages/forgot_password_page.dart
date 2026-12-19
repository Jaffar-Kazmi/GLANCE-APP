import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/app_text_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Forgot password, step 1: enter the e-mail (POST /auth/forgot-password).
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({
    super.key,
    required this.onCodeSent,
    this.initialEmail,
    this.auth,
  });

  /// Only for tests: a fake API.
  final AuthRemoteDataSource? auth;

  /// Called with the e-mail after the server accepted the request.
  final void Function(String email) onCodeSent;
  final String? initialEmail;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final AuthRemoteDataSource _auth = widget.auth ?? AuthRemoteDataSource();
  late final TextEditingController _email =
      TextEditingController(text: widget.initialEmail ?? '');
  bool _sending = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    setState(() => _sending = true);
    try {
      await _auth.forgotPassword(email: email);
      if (!mounted) return;
      AppSnackbar.show(context, 'If this email is registered, a 6-digit code was sent.');
      widget.onCodeSent(email);
    } on ApiException catch (e) {
      // e.g. 429 when too many requests
      if (mounted) AppSnackbar.show(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot password'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            children: [
              const SizedBox(height: 12),
              Center(
                child: CircleAvatar(
                  radius: 38,
                  backgroundColor: AppColors.primary.withAlpha(24),
                  child: const Icon(Icons.lock_reset_rounded, size: 38, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 22),
              const Text('Reset your password',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              const Text(
                'Enter the email you registered with and we will send you a 6-digit code.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 26),
              AppTextField(
                label: 'Email',
                hint: 'name@hospital.com',
                icon: Icons.mail_outline_rounded,
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.email],
                enabled: !_sending,
                validator: Validators.email,
                onFieldSubmitted: (_) => _send(),
              ),
              const SizedBox(height: 24),
              PrimaryButton(label: 'Send code', isLoading: _sending, onPressed: _send),
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: _sending ? null : () => Navigator.of(context).maybePop(),
                  child: const Text('Back to sign in'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
