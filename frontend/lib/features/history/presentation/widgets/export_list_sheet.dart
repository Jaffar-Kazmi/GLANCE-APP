import 'package:flutter/material.dart';
import 'package:glance_app/features/history/data/history_export.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';

/// Asks "Share PDF" or "Save to phone", then exports [rows] as a PDF list.
Future<void> showExportListSheet(
  BuildContext context, {
  required List<AssessmentSummaryModel> rows,
  required String title,
  String? subtitle,
  String? patientCode,
  HistoryExporter? exporter,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (rows.isEmpty) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('There are no screenings to export.')));
    return;
  }
  final save = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Export ${rows.length} screening${rows.length == 1 ? '' : 's'} as PDF',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          ListTile(
            key: const ValueKey('export-list-share'),
            leading: const Icon(Icons.share_outlined),
            title: const Text('Share PDF'),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            key: const ValueKey('export-list-save'),
            leading: const Icon(Icons.download_rounded),
            title: const Text('Save to phone'),
            onTap: () => Navigator.pop(ctx, true),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (save == null) return;
  try {
    final name = await (exporter ?? HistoryExporter()).export(
      rows,
      title: title,
      subtitle: subtitle,
      patientCode: patientCode,
      saveToPhone: save,
    );
    if (save && name != null) {
      messenger.showSnackBar(SnackBar(content: Text('Saved to phone: $name')));
    }
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Could not create the PDF. Please try again.')));
  }
}
