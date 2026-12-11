import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/profile/data/datasources/remote/feedback_remote_datasource.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';
import 'package:glance_app/features/profile/presentation/widgets/screenshot_picker.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/app_text_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// UC 44 + UC 45: send feedback or a bug report. Screenshot only for bug reports.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key, this.api});

  /// Injected in tests; defaults to the real API (POST /feedback).
  final FeedbackRemoteDataSource? api;

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _formKey = GlobalKey<FormState>();
  final _message = TextEditingController();
  FeedbackKind _kind = FeedbackKind.feedback;
  String? _screenshotPath;
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    final report = FeedbackReport(
      kind: _kind,
      message: _message.text.trim(),
      screenshotPath: _kind == FeedbackKind.bug ? _screenshotPath : null,
    );
    try {
      await (widget.api ?? FeedbackRemoteDataSource()).submit(report);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppSnackbar.show(context, e.message);
      return;
    }
    if (!mounted) return;
    DemoStore.I.addFeedback(report);
    setState(() => _sending = false);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle_rounded, color: AppColors.riskLow, size: 44),
        content: const Text(
          'Thank you, your feedback has been submitted',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bool isBug = _kind == FeedbackKind.bug;
    return Scaffold(
      appBar: AppBar(title: const Text('Feedback & support'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text('What would you like to send?',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final k in FeedbackKind.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: Text(k.label),
                        selected: _kind == k,
                        selectedColor: AppColors.primary.withAlpha(34),
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _kind == k ? AppColors.primaryDeep : AppColors.textSecondary,
                        ),
                        onSelected: (_) => setState(() {
                          _kind = k;
                          if (k != FeedbackKind.bug) _screenshotPath = null;
                        }),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              AppTextField(
                label: isBug ? 'What went wrong?' : 'Your feedback',
                hint: isBug
                    ? 'Describe the problem and the screen where it happened'
                    : 'Tell us what we can improve',
                icon: isBug ? Icons.bug_report_outlined : Icons.chat_bubble_outline_rounded,
                controller: _message,
                validator: Validators.feedbackMessage,
                keyboardType: TextInputType.multiline,
                minLines: 5,
                maxLines: 8,
              ),
              if (isBug) ...[
                const SizedBox(height: 16),
                ScreenshotPicker(onChanged: (path) => _screenshotPath = path),
              ],
              const SizedBox(height: 28),
              PrimaryButton(label: 'Submit', onPressed: _send, isLoading: _sending),
            ],
          ),
        ),
      ),
    );
  }
}
