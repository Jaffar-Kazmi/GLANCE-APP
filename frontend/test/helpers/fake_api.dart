import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/data/models/verdict_model.dart';

/// A tiny valid 1x1 PNG, used as the "heatmap".
final Uint8List tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

/// Same JSON the backend returns for GET /v1/assessments/{id} (Phase 3 guide).
Map<String, dynamic> detailJson({
  String status = 'completed',
  String risk = 'Moderate',
  Map<String, dynamic>? verdict,
}) =>
    {
      'assessment_id': 'c56a4180-65aa-42ec-a945-5fd21dec0538',
      'session_code': 'PAT-20261121-001',
      'status': status,
      'patient_id': '9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d',
      'patient_code': 'SG63AF',
      'patient_name': 'Muhammad Bilal',
      'patient_age': 34,
      'patient_sex': 'Male',
      'created_at': '2026-11-21T06:10:00Z',
      'ai_result': status != 'completed'
          ? null
          : {
              'result_id': '11223344-5566-7788-99aa-bbccddeeff00',
              'model_version': 'glance-fusion-v0.1-mock',
              'risk_level': risk,
              'uncertainty': 0.28,
              'needs_referral': true,
              'predictions': [
                {'condition_code': 'ANEMIA', 'risk_score': 0.72, 'confidence': 0.86},
                {'condition_code': 'PALMAR_ERYTHEMA', 'risk_score': 0.15, 'confidence': 0.84},
              ],
              'heatmaps': [
                {
                  'heatmap_id': 'aa11bb22-cc33-dd44-ee55-ff6677889900',
                  'image_id': '7f8e9d0c-1b2a-4c3d-8e9f-0a1b2c3d4e5f',
                  'surface_type': 'conjunctiva',
                  'surface_contribution': 1.0,
                  'heatmap_url': '/v1/heatmaps/aa11bb22-cc33-dd44-ee55-ff6677889900',
                },
              ],
            },
      'verdict': verdict,
    };

AssessmentDetailModel detail({String status = 'completed', String risk = 'Moderate', Map<String, dynamic>? verdict}) =>
    AssessmentDetailModel.fromJson(detailJson(status: status, risk: risk, verdict: verdict));

/// Fake of the result API. Records what the UI sent.
class FakeResultApi extends ResultRemoteDataSource {
  FakeResultApi({
    this.detailResult,
    this.verdictError,
    this.analyzeError,
    this.detailError,
    this.statuses = const ['completed'],
  }) : super(dio: Dio());

  AssessmentDetailModel? detailResult;
  ApiException? verdictError;
  ApiException? analyzeError;
  ApiException? detailError;

  /// Statuses returned by successive getDetail calls (the last one repeats).
  List<String> statuses;

  int analyzeCalls = 0;
  int detailCalls = 0;
  int heatmapCalls = 0;
  final List<Map<String, String?>> verdicts = [];

  @override
  Future<void> analyze(String assessmentId) async {
    analyzeCalls++;
    if (analyzeError != null) throw analyzeError!;
  }

  @override
  Future<AssessmentDetailModel> getDetail(String assessmentId) async {
    if (detailError != null) {
      detailCalls++;
      throw detailError!;
    }
    final i = detailCalls < statuses.length ? detailCalls : statuses.length - 1;
    detailCalls++;
    final st = statuses[i];
    return detailResult != null && st == 'completed' ? detailResult! : detail(status: st);
  }

  @override
  Future<Uint8List> heatmapBytes(String heatmapId) async {
    heatmapCalls++;
    return tinyPng;
  }

  @override
  Future<VerdictModel> submitVerdict(String assessmentId, {required String status, String? comment}) async {
    if (verdictError != null) throw verdictError!;
    verdicts.add({'status': status, 'comment': comment});
    return VerdictModel(
      verdictId: 'v1',
      status: status,
      comment: (comment ?? '').trim().isEmpty ? null : comment!.trim(),
      decidedAt: DateTime(2026, 11, 21, 6, 15),
    );
  }
}

AssessmentSummaryModel summary({
  String code = 'SG63AF',
  String name = 'Muhammad Bilal',
  String session = 'PAT-20261121-001',
  String? risk = 'Moderate',
  String? verdict,
  String status = 'completed',
}) =>
    AssessmentSummaryModel.fromJson({
      'assessment_id': 'id-$session',
      'session_code': session,
      'status': status,
      'patient_code': code,
      'patient_name': name,
      'risk_level': risk,
      'verdict_status': verdict,
      'created_at': '2026-11-21T06:10:00Z',
    });

/// Fake of the history API: answers from a list, and applies `search` like the server.
class FakeHistoryApi extends HistoryRemoteDataSource {
  FakeHistoryApi(this.rows) : super(dio: Dio());
  List<AssessmentSummaryModel> rows;
  final List<String?> searches = [];
  final List<String> hidden = [];

  @override
  Future<List<AssessmentSummaryModel>> list({String? search, bool onlyCompleted = true}) async {
    searches.add(search);
    final q = (search ?? '').trim().toLowerCase();
    return rows
        .where((r) => !onlyCompleted || r.isCompleted)
        .where((r) =>
            q.isEmpty ||
            r.sessionCode.toLowerCase().contains(q) ||
            r.patientCode.toLowerCase().contains(q) ||
            r.patientName.toLowerCase().contains(q))
        .toList();
  }

  @override
  Future<void> hide(String assessmentId) async {
    hidden.add(assessmentId);
    rows = rows.where((r) => r.assessmentId != assessmentId).toList();
  }
}
