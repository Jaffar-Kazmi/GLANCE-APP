// Table 3.27 (Export PDF report) + FR-1.42 / FR-1.43.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/history/data/datasources/local/pdf_generator_datasource.dart';
import 'package:glance_app/features/history/data/repositories/report_repository_impl.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:image/image.dart' as im;
import 'package:pdf/widgets.dart' as pw;

import '../helpers/fake_dio.dart';

Map<String, dynamic> _detailJson({String status = 'completed', bool withAi = true, String name = 'Ayesha Khan'}) => {
      'assessment_id': 'a1',
      'session_code': 'PAT-20261119-001',
      'status': status,
      'patient_id': 'p1',
      'patient_code': 'A7K9P2',
      'patient_name': name,
      'patient_age': 34,
      'patient_sex': 'Female',
      'created_at': '2026-11-19T10:30:00Z',
      if (withAi)
        'ai_result': {
          'result_id': 'r1',
          'model_version': 'vit-1.2',
          'risk_level': 'Moderate',
          'uncertainty': 0.18,
          'needs_referral': false,
          'predictions': [
            {'condition_code': 'ANEMIA', 'risk_score': 0.62, 'confidence': 0.81},
            {'condition_code': 'JAUNDICE', 'risk_score': 0.12, 'confidence': 0.9},
          ],
          'heatmaps': [
            {'heatmap_id': 'h1', 'image_id': 'img1', 'surface_type': 'conjunctiva', 'surface_contribution': 0.55},
            {'heatmap_id': 'h2', 'image_id': 'img2', 'surface_type': 'fingernails', 'surface_contribution': 0.45},
          ],
        },
      'verdict': {
        'verdict_id': 'v1',
        'verdict_status': 'Reject',
        'comment': 'Pallor not visible on exam.',
        'decided_at': '2026-11-19T11:00:00Z',
      },
    };

Uint8List _png() => Uint8List.fromList(im.encodePng(im.Image(width: 8, height: 8)));

Future<ReportPdfBuilder> _builder() async {
  pw.Font load(String f) => pw.Font.ttf(ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync()));
  return ReportPdfBuilder(regular: load('NotoSans-Regular.ttf'), bold: load('NotoSans-Bold.ttf'));
}

Future<ByteData> _asset(String key) async => ByteData.sublistView(File(key).readAsBytesSync());

void main() {
  test('FR-1.37/1.43 disclaimer text is the exact required sentence', () {
    expect(kClinicalDisclaimer,
        'This tool provides AI-assisted pre-screening insights only and does not substitute for definitive diagnostic medical evaluation');
  });

  test('TC1: a full report builds into a valid multi-section PDF', () async {
    final d = AssessmentDetailModel.fromJson(_detailJson());
    final bytes = await (await _builder()).build(ReportData(
      detail: d,
      generatedAt: DateTime(2026, 12, 11, 9, 5),
      clinicianName: 'Dr Test',
      clinicianEmail: 'dr@test.com',
      originalPhotos: {'conjunctiva': _png(), 'fingernails': _png()},
      heatmaps: {'h1': _png(), 'h2': _png()},
    ));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
  });

  test('Unicode patient names and "—"/"·" never crash the export', () async {
    final d = AssessmentDetailModel.fromJson(_detailJson(name: 'José Ñúñez — Müller · Øre'));
    final bytes = await (await _builder()).build(ReportData(detail: d, generatedAt: DateTime(2026)));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('missing / corrupt images become "Not available" instead of failing', () async {
    final d = AssessmentDetailModel.fromJson(_detailJson());
    final bytes = await (await _builder()).build(ReportData(
      detail: d,
      generatedAt: DateTime(2026),
      heatmaps: {'h1': Uint8List.fromList([1, 2, 3])}, // not an image
    ));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('file name is safe and identifies the screening', () {
    final d = AssessmentDetailModel.fromJson(_detailJson());
    expect(ReportPdfBuilder.fileName(d), 'GLANCE_PAT-20261119-001_A7K9P2.pdf');
  });

  test('exporter downloads heatmaps + originals, then shares the PDF', () async {
    final a = <FakeAdapter>[];
    final dio = fakeDio((o) {
      if (o.path.startsWith('/heatmaps/') || o.path.startsWith('/images/')) {
        return (status: 200, body: _png());
      }
      return (status: 404, body: {'detail': 'nope'});
    }, capture: a);
    Uint8List? shared;
    String? sharedName;
    final exporter = ReportExporter(
      api: ResultRemoteDataSource(dio: dio),
      loadAsset: _asset,
      share: (b, n) async {
        shared = b;
        sharedName = n;
      },
    );
    final name = await exporter.export(AssessmentDetailModel.fromJson(_detailJson()));
    expect(name, 'GLANCE_PAT-20261119-001_A7K9P2.pdf');
    expect(sharedName, name);
    expect(String.fromCharCodes(shared!.take(5)), '%PDF-');
    final paths = a.single.calls.map((c) => c.options.path).toSet();
    expect(paths, containsAll(['/heatmaps/h1', '/heatmaps/h2', '/images/img1', '/images/img2']));
  });

  test('exporter tolerates a failing heatmap download', () async {
    final dio = fakeDio((o) => (status: 500, body: {'detail': 'down'}));
    var shared = false;
    final exporter = ReportExporter(
      api: ResultRemoteDataSource(dio: dio),
      loadAsset: _asset,
      share: (b, n) async => shared = true,
    );
    await exporter.export(AssessmentDetailModel.fromJson(_detailJson()));
    expect(shared, isTrue);
  });

  test('a screening that is not completed cannot be exported', () async {
    final exporter = ReportExporter(
      api: ResultRemoteDataSource(dio: fakeDio((o) => (status: 200, body: {}))),
      loadAsset: _asset,
      share: (b, n) async {},
    );
    expect(
      exporter.export(AssessmentDetailModel.fromJson(_detailJson(status: 'analyzing', withAi: false))),
      throwsStateError,
    );
  });
}
