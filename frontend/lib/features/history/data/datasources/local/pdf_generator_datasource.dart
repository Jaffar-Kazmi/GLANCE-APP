import 'dart:typed_data';

import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Exact disclaimer text required on results AND in the PDF (FR-1.37, FR-1.43).
const String kClinicalDisclaimer =
    'This tool provides AI-assisted pre-screening insights only and does not '
    'substitute for definitive diagnostic medical evaluation';

/// Everything the PDF needs, already downloaded. Pure data, so the builder
/// can be unit-tested without a network or a device.
class ReportData {
  const ReportData({
    required this.detail,
    required this.generatedAt,
    this.clinicianName,
    this.clinicianEmail,
    this.originalPhotos = const {},
    this.heatmaps = const {},
  });

  final AssessmentDetailModel detail;
  final DateTime generatedAt;
  final String? clinicianName;
  final String? clinicianEmail;

  /// API surface_type (e.g. `fingernails`) -> original photo bytes.
  final Map<String, Uint8List> originalPhotos;

  /// heatmap_id -> Grad-CAM PNG bytes.
  final Map<String, Uint8List> heatmaps;
}

/// Builds the GLANCE screening report (FR-1.42, FR-1.43):
/// patient identifier, assessment date, original photos, explainability
/// heatmaps, risk predictions (+ confidence/uncertainty), clinician verdict
/// and the clinical disclaimer.
class ReportPdfBuilder {
  ReportPdfBuilder({required this.regular, required this.bold});

  /// Unicode TTF fonts (bundled NotoSans). The built-in Helvetica cannot draw
  /// characters such as "—", "·" or accented patient names and throws at
  /// runtime, so the report always embeds a real font.
  final pw.Font regular;
  final pw.Font bold;

  static const PdfColor _primary = PdfColor.fromInt(0xFF0F4C81);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5B6B7A);
  static const PdfColor _line = PdfColor.fromInt(0xFFD9E1E8);

  static PdfColor riskColor(RiskLevel? r) => switch (r) {
        RiskLevel.low => const PdfColor.fromInt(0xFF2E9E6A),
        RiskLevel.moderate => const PdfColor.fromInt(0xFFE09A1A),
        RiskLevel.high => const PdfColor.fromInt(0xFFC8453F),
        null => _muted,
      };

  static String two(int n) => n.toString().padLeft(2, '0');
  static String formatDate(DateTime? d) =>
      d == null ? 'Not recorded' : '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';

  static String pct(double v) => '${(v.clamp(0.0, 1.0) * 100).round()}%';

  /// File name like `GLANCE_PAT-20261119-001_A7K9P2.pdf` (safe characters only).
  static String fileName(AssessmentDetailModel d) {
    final parts = ['GLANCE', d.sessionCode, d.patientCode].where((s) => s.trim().isNotEmpty);
    return '${parts.join('_').replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '-')}.pdf';
  }

  Future<Uint8List> build(ReportData data) async {
    final d = data.detail;
    final ai = d.aiResult;
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);
    final doc = pw.Document(
      title: 'GLANCE screening report ${d.sessionCode}',
      author: data.clinicianName ?? 'GLANCE',
      creator: 'GLANCE',
      theme: theme,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
        header: (ctx) => _header(d),
        footer: (ctx) => _footer(ctx, data),
        build: (ctx) => [
          _patientBlock(data),
          pw.SizedBox(height: 14),
          _riskBlock(ai),
          if (ai != null && ai.findings.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            _sectionTitle(ai.findings.length > 1 ? 'Predicted conditions' : 'Predicted condition'),
            _findingsTable(ai),
          ] else if (ai != null && ai.topPrediction != null) ...[
            pw.SizedBox(height: 14),
            _sectionTitle('Predicted condition'),
            _predictionsTable(ai),
          ],
          if (d.verdict != null) ...[
            pw.SizedBox(height: 14),
            _sectionTitle('Clinician verdict'),
            _verdict(d),
          ],
          pw.SizedBox(height: 14),
          _sectionTitle('Surface images and explainability heatmaps'),
          ..._surfaceImages(data),
          pw.SizedBox(height: 18),
          _disclaimer(),
        ],
      ),
    );
    return doc.save();
  }

  // ------------------------------------------------------------------ parts
  pw.Widget _header(AssessmentDetailModel d) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        margin: const pw.EdgeInsets.only(bottom: 10),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _primary, width: 1.2))),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('GLANCE · Screening Report',
                style: pw.TextStyle(font: bold, fontSize: 15, color: _primary)),
            pw.Text(d.sessionCode.isEmpty ? '' : d.sessionCode,
                style: const pw.TextStyle(fontSize: 10, color: _muted)),
          ],
        ),
      );

  pw.Widget _footer(pw.Context ctx, ReportData data) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Generated ${formatDate(data.generatedAt)}',
              style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
          pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
        ],
      );

  pw.Widget _sectionTitle(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Text(t, style: pw.TextStyle(font: bold, fontSize: 12.5, color: _primary)),
      );

  pw.Widget _kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 120, child: pw.Text(k, style: const pw.TextStyle(fontSize: 10, color: _muted))),
          pw.Expanded(child: pw.Text(v.isEmpty ? '-' : v, style: const pw.TextStyle(fontSize: 10))),
        ]),
      );

  pw.Widget _patientBlock(ReportData data) {
    final d = data.detail;
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _kv('Patient code', d.patientCode),
        _kv('Patient name', d.patientName),
        _kv('Age / Sex', '${d.patientAge > 0 ? '${d.patientAge} y' : '-'} / ${d.patientSex.isEmpty ? '-' : d.patientSex}'),
        _kv('Session code', d.sessionCode),
        _kv('Assessment date', formatDate(d.createdAt)),
        _kv('Status', d.status),
        if (d.aiResult?.modelVersion.isNotEmpty ?? false) _kv('AI model version', d.aiResult!.modelVersion),
        if ((data.clinicianName ?? '').isNotEmpty || (data.clinicianEmail ?? '').isNotEmpty)
          _kv('Clinician', [data.clinicianName, data.clinicianEmail].where((s) => (s ?? '').isNotEmpty).join(' · ')),
      ]),
    );
  }

  pw.Widget _riskBlock(AiResultModel? ai) {
    final risk = ai?.risk;
    final color = riskColor(risk);
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: color, width: 1.2),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Overall screening risk', style: const pw.TextStyle(fontSize: 10, color: _muted)),
        pw.SizedBox(height: 2),
        pw.Text(risk?.label ?? 'Result not available',
            style: pw.TextStyle(font: bold, fontSize: 18, color: color)),
        if (risk != null) ...[
          pw.SizedBox(height: 4),
          pw.Text('Recommendation: ${risk.recommendation}', style: const pw.TextStyle(fontSize: 10.5)),
        ],
        if (ai != null) ...[
          pw.SizedBox(height: 4),
          pw.Text(
            'Uncertainty: ${pct(ai.uncertainty)}'
            '${ai.needsReferral ? '   ·   Referral recommended' : ''}',
            style: const pw.TextStyle(fontSize: 10, color: _muted),
          ),
        ],
      ]),
    );
  }

  pw.Widget _predictionsTable(AiResultModel ai) => pw.TableHelper.fromTextArray(
        headers: const ['Condition', 'Risk score', 'Model confidence'],
        data: [
          // Only the model's top prediction (one disease per surface).
          for (final p in [ai.topPrediction!]) [p.label, pct(p.riskScore), pct(p.confidence)],
        ],
        headerStyle: pw.TextStyle(font: bold, fontSize: 10, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _primary),
        cellStyle: const pw.TextStyle(fontSize: 10),
        cellAlignments: const {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight},
        border: pw.TableBorder.all(color: _line, width: 0.6),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      );

  /// The two models combined (see combineFindings): one row per finding.
  pw.Widget _findingsTable(AiResultModel ai) => pw.TableHelper.fromTextArray(
        headers: const ['Condition', 'Model confidence'],
        data: [
          for (final f in ai.findings)
            [
              f.name,
              f.source == 'anemia'
                  ? (f.anemiaWord ?? '-')
                  : (f.confidence == null ? '-' : pct(f.confidence!)),
            ],
        ],
        headerStyle: pw.TextStyle(font: bold, fontSize: 10, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _primary),
        cellStyle: const pw.TextStyle(fontSize: 10),
        cellAlignments: const {1: pw.Alignment.centerRight},
        border: pw.TableBorder.all(color: _line, width: 0.6),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      );

  pw.Widget _verdict(AssessmentDetailModel d) {
    final v = d.verdict!;
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _kv('Decision', v.isConfirm ? 'Confirmed AI result' : 'Rejected AI result'),
      if ((v.comment ?? '').trim().isNotEmpty) _kv('Comment', v.comment!.trim()),
      _kv('Recorded', formatDate(v.decidedAt)),
    ]);
  }

  List<pw.Widget> _surfaceImages(ReportData data) {
    final ai = data.detail.aiResult;
    // One row per surface: union of uploaded photos and heatmaps, in the
    // app's surface order, so nothing is silently dropped.
    final surfaces = <String>{
      ...data.originalPhotos.keys,
      ...?ai?.heatmaps.map((h) => h.surfaceType),
    }.toList();
    if (surfaces.isEmpty) {
      return [pw.Text('No surface images available for this screening.', style: const pw.TextStyle(fontSize: 10))];
    }
    return [
      for (final s in surfaces) _surfaceRow(s, data, ai?.heatmaps.where((h) => h.surfaceType == s).toList() ?? []),
    ];
  }

  pw.Widget _imageBox(Uint8List? bytes, String caption) {
    pw.Widget body;
    if (bytes == null || bytes.isEmpty) {
      body = pw.Center(child: pw.Text('Not available', style: const pw.TextStyle(fontSize: 9, color: _muted)));
    } else {
      try {
        body = pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain);
      } catch (_) {
        body = pw.Center(child: pw.Text('Unreadable image', style: const pw.TextStyle(fontSize: 9, color: _muted)));
      }
    }
    return pw.Column(children: [
      pw.Container(
        height: 150,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _line)),
        child: body,
      ),
      pw.SizedBox(height: 3),
      pw.Text(caption, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
    ]);
  }

  pw.Widget _surfaceRow(String surfaceType, ReportData data, List<HeatmapModel> hms) {
    final label = bodySurfaceFromApi(surfaceType)?.label ?? surfaceType;
    final hm = hms.isEmpty ? null : hms.first;
    final contribution = hm?.contribution;
    final uncertainty = hm?.uncertainty; // FR-1.33, per surface
    final extras = [
      if (contribution != null) 'surface contribution ${pct(contribution)}',
      if (uncertainty != null) 'uncertainty ${pct(uncertainty)}',
    ];
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(
          extras.isEmpty ? label : '$label  (${extras.join(', ')})',
          style: pw.TextStyle(font: bold, fontSize: 10.5),
        ),
        pw.SizedBox(height: 4),
        pw.Row(children: [
          pw.Expanded(child: _imageBox(data.originalPhotos[surfaceType], 'Original photo')),
          pw.SizedBox(width: 10),
          pw.Expanded(child: _imageBox(hm == null ? null : data.heatmaps[hm.heatmapId], 'Grad-CAM heatmap')),
        ]),
      ]),
    );
  }

  pw.Widget _disclaimer() => pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: const PdfColor.fromInt(0xFFFFF6E5),
          border: pw.Border.all(color: const PdfColor.fromInt(0xFFE09A1A)),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Text('Clinical disclaimer: $kClinicalDisclaimer.',
            style: pw.TextStyle(font: bold, fontSize: 9.5)),
      );
}
