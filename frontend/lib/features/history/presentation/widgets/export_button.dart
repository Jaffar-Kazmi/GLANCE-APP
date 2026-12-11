import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/history/data/repositories/report_repository_impl.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';

/// "Export PDF report" (FR-1.42). Disabled until the screening is completed.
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
  bool _busy = false;

  bool get _enabled => widget.detail.isCompleted && widget.detail.aiResult != null;

  Future<void> _export() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await (widget.exporter ?? ReportExporter()).export(widget.detail, session: widget.session);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: ${e.message}')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not create the PDF report. Please try again.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: const ValueKey('export-pdf'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: _enabled && !_busy ? _export : null,
      icon: _busy
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
          : const Icon(Icons.picture_as_pdf_outlined),
      label: Text(_busy ? 'Preparing PDF...' : 'Export PDF report'),
    );
  }
}
