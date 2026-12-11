import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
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
    DateTime Function()? now,
  })  : _api = api ?? ResultRemoteDataSource(),
        _loadAsset = loadAsset ?? rootBundle.load,
        _share = share ?? _systemShare,
        _now = now ?? DateTime.now;

  final ResultRemoteDataSource _api;
  final Future<ByteData> Function(String key) _loadAsset;
  final Future<void> Function(Uint8List bytes, String filename) _share;
  final DateTime Function() _now;

  static Future<void> _systemShare(Uint8List bytes, String filename) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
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

  /// Full export: collect -> build -> share. Returns the file name used.
  Future<String> export(AssessmentDetailModel detail, {ScreeningSession? session}) async {
    if (!detail.isCompleted || detail.aiResult == null) {
      throw StateError('Only completed screenings can be exported.');
    }
    final data = await collect(detail, session: session);
    final bytes = await buildPdf(data);
    final name = ReportPdfBuilder.fileName(detail);
    await _share(bytes, name);
    return name;
  }
}
