import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/verdict_model.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Clinician verdict (FR-1.36): Confirm or Reject the AI result.
/// Reject needs a comment of at least 10 characters.
/// Talks to POST /v1/assessments/{id}/verdict.
class VerdictPanel extends StatefulWidget {
  const VerdictPanel({
    super.key,
    required this.assessmentId,
    required this.api,
    this.initial,
    this.onSaved,
  });

  final String assessmentId;
  final ResultRemoteDataSource api;
  final VerdictModel? initial;
  final void Function(VerdictModel verdict)? onSaved;

  static const int minRejectChars = 10;

  @override
  State<VerdictPanel> createState() => _VerdictPanelState();
}

class _VerdictPanelState extends State<VerdictPanel> {
  late final TextEditingController _comment = TextEditingController(text: widget.initial?.comment ?? '');
  late String? _choice = widget.initial?.status;
  VerdictModel? _saved;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _saved = widget.initial;
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final choice = _choice;
    final comment = _comment.text.trim();
    if (choice == null) {
      setState(() => _error = 'Please choose Confirm AI Result or Reject AI Result.');
      return;
    }
    if (choice == VerdictModel.reject && comment.length < VerdictPanel.minRejectChars) {
      setState(() => _error = 'A comment of at least ${VerdictPanel.minRejectChars} characters is required when rejecting the AI result.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final v = await widget.api.submitVerdict(widget.assessmentId, status: choice, comment: comment);
      if (!mounted) return;
      setState(() => _saved = v);
      widget.onSaved?.call(v);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Verdict saved')));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _choiceButton(String value, String label, IconData icon, Color color) {
    final selected = _choice == value;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _saving ? null : () => setState(() {
          _choice = value;
          _error = null;
        }),
        icon: Icon(icon, color: selected ? Colors.white : color),
        label: Text(label, style: TextStyle(color: selected ? Colors.white : color, fontWeight: FontWeight.w700)),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: selected ? color : Colors.white,
          side: BorderSide(color: color),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    final rejecting = _choice == VerdictModel.reject;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Clinician verdict', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            saved == null
                ? 'Do you agree with the AI result?'
                : 'Saved: ${saved.isConfirm ? 'Confirmed' : 'Rejected'}. You can change it below.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          // FR-1.57.1: the two options carry the exact wording from the spec.
          // Stacked so the longer labels never get cut on small phones.
          _choiceButton(VerdictModel.confirm, 'Confirm AI Result', Icons.check_circle_outline, AppColors.riskLow),
          const SizedBox(height: 10),
          _choiceButton(VerdictModel.reject, 'Reject AI Result', Icons.cancel_outlined, AppColors.riskHigh),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            enabled: !_saving,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(
              labelText: rejecting ? 'Reason (required, min ${VerdictPanel.minRejectChars} characters)' : 'Comment (optional)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
            ),
          PrimaryButton(
            label: saved == null ? 'Submit verdict' : 'Update verdict',
            isLoading: _saving,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
