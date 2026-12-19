import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/history/data/datasources/local/pdf_generator_datasource.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/data/repositories/report_repository_impl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Exports a list of screenings (the History tab with its filter, or one
/// patient's visits) as a PDF table: date, session, patient, risk, verdict.
class HistoryExporter {
  HistoryExporter({
    Future<ByteData> Function(String key)? loadAsset,
    Future<void> Function(Uint8List bytes, String filename)? share,
    Future<String?> Function(Uint8List bytes, String filename)? save,
    DateTime Function()? now,
  })  : _loadAsset = loadAsset ?? rootBundle.load,
        _share = share ?? ReportExporter.systemShare,
        _save = save ?? ReportExporter.systemSave,
        _now = now ?? DateTime.now;

  final Future<ByteData> Function(String key) _loadAsset;
  final Future<void> Function(Uint8List bytes, String filename) _share;
  final Future<String?> Function(Uint8List bytes, String filename) _save;
  final DateTime Function() _now;

  static const PdfColor _primary = PdfColor.fromInt(0xFF0F4C81);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5B6B7A);

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String verdictText(String? v) => switch (v) {
        'Confirm' => 'Confirmed',
        'Reject' => 'Rejected',
        _ => 'Not reviewed',
      };

  static String fileName(DateTime now, {String? patientCode}) {
    final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return patientCode == null ? 'GLANCE_History_$stamp.pdf' : 'GLANCE_Patient_${patientCode}_$stamp.pdf';
  }

  Future<Uint8List> buildPdf(
    List<AssessmentSummaryModel> rows, {
    required String title,
    String? subtitle,
  }) async {
    final regular = pw.Font.ttf(await _loadAsset('assets/fonts/NotoSans-Regular.ttf'));
    final bold = pw.Font.ttf(await _loadAsset('assets/fonts/NotoSans-Bold.ttf'));
    final store = DemoStore.I;
    final now = _now();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('GLANCE', style: pw.TextStyle(color: _primary, fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            pw.Text(title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            if (subtitle != null && subtitle.isNotEmpty)
              pw.Text(subtitle, style: const pw.TextStyle(color: _muted, fontSize: 10)),
            pw.Text(
              'Exported ${_date(now)} by ${store.userName.isEmpty ? 'clinician' : store.userName} · ${rows.length} screening${rows.length == 1 ? '' : 's'}',
              style: const pw.TextStyle(color: _muted, fontSize: 10),
            ),
            pw.SizedBox(height: 12),
          ],
        ),
        footer: (ctx) => pw.Column(children: [
          pw.Text(kClinicalDisclaimer, style: const pw.TextStyle(color: _muted, fontSize: 8)),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: const pw.TextStyle(color: _muted, fontSize: 8)),
          ),
        ]),
        build: (_) => [
          if (rows.isEmpty)
            pw.Text('No screenings match this filter.')
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Date', 'Session', 'Patient', 'Risk', 'Verdict'],
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: _primary),
              cellStyle: const pw.TextStyle(fontSize: 9.5),
              cellAlignment: pw.Alignment.centerLeft,
              data: [
                for (final r in rows)
                  [
                    _date(r.createdAt),
                    r.sessionCode,
                    '${r.patientName} (${r.patientCode})',
                    r.risk?.label ?? 'Pending',
                    verdictText(r.verdictStatus),
                  ],
              ],
            ),
        ],
      ),
    );
    return doc.save();
  }

  /// Builds the PDF and shares it, or saves it to the phone when [saveToPhone].
  /// Returns the file name, or null when saving was cancelled.
  Future<String?> export(
    List<AssessmentSummaryModel> rows, {
    required String title,
    String? subtitle,
    String? patientCode,
    bool saveToPhone = false,
  }) async {
    final bytes = await buildPdf(rows, title: title, subtitle: subtitle);
    final name = fileName(_now(), patientCode: patientCode);
    if (saveToPhone) {
      final saved = await _save(bytes, name);
      return saved == null ? null : name;
    }
    await _share(bytes, name);
    return name;
  }
}
