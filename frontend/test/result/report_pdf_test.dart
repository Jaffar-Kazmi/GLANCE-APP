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

  test('result blocks: report builds with two heatmaps per surface and no oral anemia part', () async {
    Map<String, dynamic> block(String surface, String photo, {bool anemia = true}) => {
          'surface': surface,
          'risk_level': 'Moderate',
          'risk_source': anemia ? 'anemia' : 'disease',
          'result_labels': [anemia ? 'Anemia' : 'Benign'],
          'disease': {
            'label': anemia ? 'Healthy_Nail' : 'Benign',
            'probabilities': {'Healthy_Nail': 0.9},
            'confidence': 0.9,
            'uncertainty': 0.1,
            'heatmap': '${surface}_disease_$photo',
          },
          'anemia': anemia
              ? {
                  'call': 'Anemic',
                  'p_anemic': 0.5612,
                  'uncertainty': 0.2,
                  'heatmap': '${surface}_anemia_$photo',
                  'heatmap_available': true,
                }
              : null,
          'quality': {'ok': true, 'message': null},
          'disclaimer': 'AI-assisted pre-screening only, not a diagnosis',
          'photo_id': photo,
        };
    final json = _detailJson();
    json['ai_result'] = {
      'result_id': 'r1',
      'model_version': 'glance-models-v1',
      'risk_level': 'Moderate',
      'uncertainty': 0.2,
      'needs_referral': false,
      'surfaces': [block('nail', 'p1'), block('oral', 'p2', anemia: false)],
      'predictions': [],
    };
    final d = AssessmentDetailModel.fromJson(json);
    expect(d.aiResult!.heatmaps, hasLength(3));
    final bytes = await (await _builder()).build(ReportData(
      detail: d,
      generatedAt: DateTime(2026, 12, 11),
      originalPhotos: {'fingernails': _png(), 'oral_cavity': _png()},
      heatmaps: {
        'nail_disease_p1': _png(),
        'nail_anemia_p1': _png(),
        'oral_disease_p2': _png(),
      },
    ));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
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

  test('Save to phone: same PDF goes to the save dialog, not the share sheet', () async {
    final dio = fakeDio((o) => (status: 200, body: _png()));
    var shared = false;
    Uint8List? saved;
    String? savedName;
    final exporter = ReportExporter(
      api: ResultRemoteDataSource(dio: dio),
      loadAsset: _asset,
      share: (b, n) async => shared = true,
      save: (b, n) async {
        saved = b;
        savedName = n;
        return '/storage/emulated/0/Download/$n';
      },
    );
    final name = await exporter.export(AssessmentDetailModel.fromJson(_detailJson()), saveToPhone: true);
    expect(name, 'GLANCE_PAT-20261119-001_A7K9P2.pdf');
    expect(savedName, name);
    expect(String.fromCharCodes(saved!.take(5)), '%PDF-');
    expect(shared, isFalse);
  });

  test('Save to phone cancelled returns null', () async {
    final exporter = ReportExporter(
      api: ResultRemoteDataSource(dio: fakeDio((o) => (status: 200, body: _png()))),
      loadAsset: _asset,
      share: (b, n) async {},
      save: (b, n) async => null,
    );
    expect(await exporter.export(AssessmentDetailModel.fromJson(_detailJson()), saveToPhone: true), isNull);
  });

  test('only the top predicted disease is reported', () {
    final ai = AssessmentDetailModel.fromJson(_detailJson()).aiResult!;
    expect(ai.predictions, hasLength(2));
    expect(ai.topPrediction!.conditionCode, 'ANEMIA');
    final tie = AiResultModel.fromJson({
      'predictions': [
        {'condition_code': 'A', 'risk_score': 0.5, 'confidence': 0.6},
        {'condition_code': 'B', 'risk_score': 0.5, 'confidence': 0.9},
      ],
    });
    expect(tie.topPrediction!.conditionCode, 'B');
    expect(AiResultModel.fromJson({'predictions': []}).topPrediction, isNull);
  });
}
