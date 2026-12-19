import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';

/// Screening history endpoints (Phase 3 guide, Step 4.2 + Phase 2 Step 4.2).
class HistoryRemoteDataSource {
  HistoryRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  /// GET /assessments?search=  (newest first, this clinician only, hidden ones
  /// excluded). The server matches session_code, patient_code or patient_name.
  /// [onlyCompleted] drops drafts / failed runs: History shows finished screenings.
  Future<List<AssessmentSummaryModel>> list({String? search, bool onlyCompleted = true}) =>
      _guard(() async {
        final q = search?.trim() ?? '';
        final res = await _dio.get<dynamic>(
          '/assessments',
          queryParameters: q.isEmpty ? null : {'search': q},
        );
        final rows = [
          for (final e in (res.data as List<dynamic>))
            AssessmentSummaryModel.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
        return onlyCompleted ? rows.where((r) => r.isCompleted).toList() : rows;
      });

  /// DELETE /assessments/{id}. A completed screening is only hidden from the
  /// dashboard (the clinical audit record is kept on the server, FR-1.51).
  Future<void> hide(String assessmentId) => _guard(() async {
        await _dio.delete<dynamic>('/assessments/$assessmentId');
      });
}
