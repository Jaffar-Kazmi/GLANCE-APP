import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/history/data/repositories/report_repository_impl.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';

/// PDF report (FR-1.42): "Share PDF" and "Save to phone".
/// Disabled until the screening is completed.
class ExportReportButton extends StatefulWidget {
  const ExportReportButton({super.key, required this.detail, this.session, this.exporter});

  final AssessmentDetailModel detail;
  final ScreeningSession? session;

  /// Only for tests.
  final ReportExporter? exporter;

  @override
  State<ExportReportButton> createState() => _ExportReportButtonState();
}

class _ExportReportButtonState extends State<ExportReportButton> {
  /// null = idle, false = sharing, true = saving.
  bool? _busy;

  bool get _enabled => widget.detail.isCompleted && widget.detail.aiResult != null;

  Future<void> _run({required bool save}) async {
    setState(() => _busy = save);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final name = await (widget.exporter ?? ReportExporter())
          .export(widget.detail, session: widget.session, saveToPhone: save);
      if (save && name != null) {
        messenger.showSnackBar(SnackBar(content: Text('Saved to phone: $name')));
      }
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not create the report. ${e.message}')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not create the PDF report. Please try again.')));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _button({required Key key, required bool save, required IconData icon, required String label}) {
    final busyHere = _busy == save;
    return OutlinedButton.icon(
      key: key,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: _enabled && _busy == null ? () => _run(save: save) : null,
      icon: busyHere
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
          : Icon(icon),
      label: Text(busyHere ? 'Preparing PDF...' : label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _button(
            key: const ValueKey('export-pdf'),
            save: false,
            icon: Icons.share_outlined,
            label: 'Share PDF',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _button(
            key: const ValueKey('save-pdf'),
            save: true,
            icon: Icons.download_rounded,
            label: 'Save to phone',
          ),
        ),
      ],
    );
  }
}
