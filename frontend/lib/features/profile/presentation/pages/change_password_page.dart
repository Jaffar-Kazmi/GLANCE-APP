import 'package:flutter/material.dart';
import 'package:glance_app/app.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/services/auth_session.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/auth/presentation/widgets/password_strength_indicator.dart';
import 'package:glance_app/features/profile/data/datasources/remote/profile_remote_datasource.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/password_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// UC 18: change password from the profile.
/// Rules: security validation (FR-1.13) and not identical to the old one (FR-1.14).
/// The server checks the current password and revokes every session, so on
/// success the clinician signs in again with the new password.
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key, this.api});

  /// Injected in tests; defaults to the real API.
  final ProfileRemoteDataSource? api;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _currentError;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    _currentError = null; // a new attempt clears the server's last answer
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await (widget.api ?? ProfileRemoteDataSource())
          .changePassword(currentPassword: _current.text, newPassword: _new.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if ((e.serverText ?? '').toLowerCase().contains('current password')) _currentError = e.message;
      });
      _formKey.currentState?.validate();
      AppSnackbar.show(context, e.message);
      return;
    }
    if (!mounted) return;
    // Every session was revoked by the server: sign in again.
    await AuthSession.I.endSession(revoke: false);
    DemoStore.I.reset();
    if (!mounted) return;
    AppSnackbar.show(context, 'Password changed. Please log in with your new password.');
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => buildLoginPage(prefillEmail: DemoStore.I.userEmail)),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: !DemoStore.I.hasPassword
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'You sign in with Google, so this account has no GLANCE password to change. '
                  'Use "Forgot password" on the login screen if you want to add one.',
                  key: Key('google-only-password-note'),
                ),
              )
            : Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              PasswordField(
                controller: _current,
                label: 'Current password',
                hint: 'Enter your current password',
                textInputAction: TextInputAction.next,
                validator: (v) {
                  final String? basic = Validators.requiredPassword(v);
                  if (basic != null) return basic;
                  return _currentError; // set from the server's answer
                },
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _new,
                label: 'New password',
                hint: 'Create a new password',
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    Validators.newPassword(v) ?? Validators.differentFromOld(v, _current.text),
              ),
              PasswordStrengthIndicator(controller: _new),
              const SizedBox(height: 16),
              PasswordField(
                controller: _confirm,
                label: 'Confirm new password',
                hint: 'Re-enter the new password',
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                validator: (v) => Validators.confirmPassword(v, _new.text),
              ),
              const SizedBox(height: 28),
              PrimaryButton(label: 'Update password', onPressed: _save, isLoading: _saving),
            ],
          ),
        ),
      ),
    );
  }
}
