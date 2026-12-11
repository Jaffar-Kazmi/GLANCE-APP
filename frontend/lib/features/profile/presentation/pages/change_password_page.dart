import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/auth/presentation/widgets/password_strength_indicator.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/password_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// UC 18: change password from the profile.
/// Rules: security validation (FR-1.13) and not identical to the old one (FR-1.14).
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    // TODO: call the change_password use case when the backend is ready.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    final bool ok = DemoStore.I.changePassword(_current.text, _new.text);
    if (!ok) {
      setState(() => _saving = false);
      AppSnackbar.show(context, 'Could not change the password. Please try again.');
      return;
    }
    AppSnackbar.show(context, 'Password changed successfully');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Form(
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
                  if (v != DemoStore.I.password) return 'Current password is incorrect';
                  return null;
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
                    Validators.newPassword(v) ??
                    Validators.differentFromOld(v, DemoStore.I.password),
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
