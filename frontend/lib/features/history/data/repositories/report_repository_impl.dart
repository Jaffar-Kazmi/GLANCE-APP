import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/assessment/data/models/assessment_model.dart';
import 'package:glance_app/features/history/data/datasources/local/pdf_generator_datasource.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Collects everything for the PDF (FR-1.42/1.43), builds it and hands it to
/// the system share sheet / print dialog.
class ReportExporter {
  ReportExporter({
    ResultRemoteDataSource? api,
    Future<ByteData> Function(String key)? loadAsset,
    Future<void> Function(Uint8List bytes, String filename)? share,
    Future<String?> Function(Uint8List bytes, String filename)? save,
    DateTime Function()? now,
  })  : _api = api ?? ResultRemoteDataSource(),
        _loadAsset = loadAsset ?? rootBundle.load,
        _share = share ?? _systemShare,
        _save = save ?? _systemSave,
        _now = now ?? DateTime.now;

  final ResultRemoteDataSource _api;
  final Future<ByteData> Function(String key) _loadAsset;
  final Future<void> Function(Uint8List bytes, String filename) _share;
  final Future<String?> Function(Uint8List bytes, String filename) _save;
  final DateTime Function() _now;

  static Future<void> _systemShare(Uint8List bytes, String filename) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  /// "Save to phone": the system save dialog (Android: Downloads by default,
  /// iOS: Files). Returns where it was saved, or null if the user cancelled.
  static Future<String?> _systemSave(Uint8List bytes, String filename) {
    return FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(data: bytes, fileName: filename, mimeTypesFilter: const ['application/pdf']),
    );
  }

  /// Downloads heatmaps (and originals not on this phone). A single missing
  /// image never aborts the export: that cell says "Not available" instead.
  Future<ReportData> collect(AssessmentDetailModel detail, {ScreeningSession? session}) async {
    final heatmaps = <String, Uint8List>{};
    final originals = <String, Uint8List>{};
    final ai = detail.aiResult;

    // Original photos captured on THIS phone (right after analysis).
    if (session != null) {
      for (final e in session.images.entries) {
        try {
          final f = File(e.value);
          if (await f.exists()) originals[surfaceApiValue(e.key)] = await f.readAsBytes();
        } catch (_) {}
      }
    }

    for (final h in ai?.heatmaps ?? const <HeatmapModel>[]) {
      try {
        heatmaps[h.heatmapId] = await _api.heatmapBytes(h.heatmapId);
      } catch (_) {}
      if (!originals.containsKey(h.surfaceType) && h.imageId.isNotEmpty) {
        try {
          final bytes = await _api.originalImageBytes(h.imageId);
          if (bytes.isNotEmpty) originals[h.surfaceType] = bytes;
        } catch (_) {}
      }
    }

    final store = DemoStore.I;
    return ReportData(
      detail: detail,
      generatedAt: _now(),
      clinicianName: store.userName,
      clinicianEmail: store.userEmail,
      originalPhotos: originals,
      heatmaps: heatmaps,
    );
  }

  Future<ReportPdfBuilder> _builder() async {
    final regular = pw.Font.ttf(await _loadAsset('assets/fonts/NotoSans-Regular.ttf'));
    final bold = pw.Font.ttf(await _loadAsset('assets/fonts/NotoSans-Bold.ttf'));
    return ReportPdfBuilder(regular: regular, bold: bold);
  }

  Future<Uint8List> buildPdf(ReportData data) async => (await _builder()).build(data);

  /// Full export: collect -> build -> share (or save to the phone when
  /// [saveToPhone]). Returns the file name, or null if saving was cancelled.
  Future<String?> export(AssessmentDetailModel detail, {ScreeningSession? session, bool saveToPhone = false}) async {
    if (!detail.isCompleted || detail.aiResult == null) {
      throw StateError('Only completed screenings can be exported.');
    }
    final data = await collect(detail, session: session);
    final bytes = await buildPdf(data);
    final name = ReportPdfBuilder.fileName(detail);
    if (saveToPhone) {
      final saved = await _save(bytes, name);
      return saved == null ? null : name;
    }
    await _share(bytes, name);
    return name;
  }
}
