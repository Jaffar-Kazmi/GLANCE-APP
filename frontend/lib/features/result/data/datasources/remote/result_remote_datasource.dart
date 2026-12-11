import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/data/models/verdict_model.dart';

/// AI screening endpoints (Phase 3 guide, Steps 2, 3 and 4.1).
/// Every method throws [ApiException] on failure.
class ResultRemoteDataSource {
  ResultRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  /// POST /assessments/{id}/analyze -> 202. The server now runs decryption +
  /// inference in the background (status becomes "analyzing").
  /// HTTP 400 when no surface image has been uploaded.
  Future<void> analyze(String assessmentId) => _guard(() async {
        await _dio.post<dynamic>('/assessments/$assessmentId/analyze');
      });

  /// GET /assessments/{id}. Poll this while `status == "analyzing"`.
  /// Once `completed`, `aiResult` holds the decrypted predictions + heatmaps.
  Future<AssessmentDetailModel> getDetail(String assessmentId) => _guard(() async {
        final res = await _dio.get<dynamic>('/assessments/$assessmentId');
        return AssessmentDetailModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });

  /// GET /heatmaps/{id} -> raw PNG bytes (Grad-CAM overlay).
  /// Needs the Bearer token (added by the Dio interceptor).
  /// Note: the server's `heatmap_url` starts with /v1, but our base URL
  /// already ends with /v1, so we build the path from the id instead.
  Future<Uint8List> heatmapBytes(String heatmapId) => _guard(() async {
        final res = await _dio.get<List<int>>(
          '/heatmaps/$heatmapId',
          options: Options(responseType: ResponseType.bytes, headers: const {'Accept': 'image/png'}),
        );
        return Uint8List.fromList(res.data ?? const <int>[]);
      });

  /// GET /images/{image_id} -> the decrypted ORIGINAL surface photo (for the
  /// PDF report, FR-1.43). Needs the matching backend route; if your backend
  /// serves originals on another path, change it here only.
  Future<Uint8List> originalImageBytes(String imageId) => _guard(() async {
        final res = await _dio.get<List<int>>(
          '/images/$imageId',
          options: Options(responseType: ResponseType.bytes, headers: const {'Accept': 'image/*'}),
        );
        return Uint8List.fromList(res.data ?? const <int>[]);
      });

  /// POST /assessments/{id}/verdict (FR-1.36).
  /// [status] is 'Confirm' or 'Reject'; a Reject needs a comment of at
  /// least 10 characters (the server answers HTTP 400 otherwise).
  Future<VerdictModel> submitVerdict(
    String assessmentId, {
    required String status,
    String? comment,
  }) =>
      _guard(() async {
        final text = comment?.trim() ?? '';
        final res = await _dio.post<dynamic>('/assessments/$assessmentId/verdict', data: {
          'verdict_status': status,
          if (text.isNotEmpty) 'comment': text,
        });
        return VerdictModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });
}
