import 'package:flutter/material.dart';
import 'package:glance_app/app.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/services/auth_session.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/profile/data/datasources/remote/profile_remote_datasource.dart';
import 'package:glance_app/shared/widgets/app_checkbox.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/password_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// UC 20 + UC 21: request account deletion.
/// The account is deactivated for 30 days. Only if the clinician does not log in
/// during that time, the worker deletes patients, assessments and photos
/// (anonymized audit logs are kept). Logging in again cancels the deletion.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, this.api});

  /// Injected in tests; defaults to the real API (DELETE /me).
  final ProfileRemoteDataSource? api;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _understand = false;
  bool _checkError = false;
  bool _loading = false;
  String? _passwordError;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    _passwordError = null;
    final bool formOk = _formKey.currentState?.validate() ?? false;
    setState(() => _checkError = !_understand);
    if (!formOk || !_understand) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Request account deletion?'),
        content: const Text(
          'Your account will be deactivated now. If you do not log in within 30 days, everything will be permanently deleted.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Deactivate', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);
    try {
      await (widget.api ?? ProfileRemoteDataSource())
          .requestAccountDeletion(password: DemoStore.I.hasPassword ? _password.text : null);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (e.statusCode == 400) _passwordError = e.message;
      });
      _formKey.currentState?.validate();
      AppSnackbar.show(context, e.message);
      return;
    }
    if (!mounted) return;

    DemoStore.I.requestAccountDeletion();
    // The server revoked every session; clear this phone too.
    await AuthSession.I.endSession(revoke: false);
    if (!mounted) return;
    AppSnackbar.show(
      context,
      'Account deactivated. Log in within 30 days to cancel the deletion.',
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => buildLoginPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delete account'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.error.withAlpha(18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.error.withAlpha(70)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.warning_amber_rounded, color: AppColors.error),
                      SizedBox(width: 8),
                      Text('Before you continue',
                          style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.error)),
                    ]),
                    SizedBox(height: 10),
                    _Point('Your account is deactivated for 30 days.'),
                    _Point('If you log in during these 30 days, deletion is cancelled and nothing is lost.'),
                    _Point('If you do not, all your patients, assessments and surface photographs are permanently deleted.'),
                    _Point('Anonymized audit logs are kept, without your identity.'),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              if (DemoStore.I.hasPassword)
                PasswordField(
                  controller: _password,
                  label: 'Confirm your password',
                  hint: 'Enter your password',
                  textInputAction: TextInputAction.done,
                  validator: (v) => Validators.requiredPassword(v) ?? _passwordError,
                ),
              const SizedBox(height: 16),
              AppCheckbox(
                value: _understand,
                hasError: _checkError,
                onChanged: (v) => setState(() {
                  _understand = v;
                  if (v) _checkError = false;
                }),
                child: const Text(
                  'I understand that my data will be permanently deleted after 30 days without login.',
                  style: TextStyle(fontSize: 13.5, height: 1.35),
                ),
              ),
              if (_checkError)
                const Padding(
                  padding: EdgeInsets.only(top: 6, left: 30),
                  child: Text('Please confirm to continue',
                      style: TextStyle(fontSize: 12.5, color: AppColors.error)),
                ),
              const SizedBox(height: 28),
              PrimaryButton(label: 'Request deletion', onPressed: _submit, isLoading: _loading),
            ],
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6, right: 8),
            child: Icon(Icons.circle, size: 5, color: AppColors.textSecondary),
          ),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, height: 1.35)),
          ),
        ],
      ),
    );
  }
}
