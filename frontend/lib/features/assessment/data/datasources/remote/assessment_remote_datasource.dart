import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/assessment/data/models/assessment_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// Assessment endpoints (Phase 2 guide, Steps 3 and 4).
class AssessmentRemoteDataSource {
  AssessmentRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  /// POST /assessments. Server rejects (HTTP 400) when consent is false.
  Future<AssessmentModel> create({
    required String patientId,
    required bool consentGiven,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>('/assessments', data: {
          'patient_id': patientId,
          'consent_given': consentGiven,
        });
        return AssessmentModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });

  /// POST /assessments/{id}/images (multipart). Uploading the same surface
  /// again REPLACES the old photo on the server (retake).
  ///
  /// Option B (automatic validation): unless [skipValidation] is true the
  /// backend runs the 6-class surface validator BEFORE AES-256 encryption and
  /// answers HTTP 422 when the photo is the wrong body part, a non-clinical
  /// object ("other") or below the 0.75 confidence threshold. That 422 is
  /// thrown as an [ApiException] whose `details` hold `message`,
  /// `expected_surface`, `detected_surface`, `confidence` and `threshold`
  /// (parse it with `SurfaceValidationResult.fromRejection`).
  ///
  /// Pass [skipValidation] = true ONLY when this exact file already passed
  /// `POST /assessments/validate-surface` (Option A) for this capture.
  Future<void> uploadImage({
    required String assessmentId,
    required BodySurface surface,
    required String filePath,
    required double lightingScore,
    required double blurScore,
    required bool qualityPassed,
    bool skipValidation = false,
    void Function(int sent, int total)? onProgress,
  }) =>
      _guard(() async {
        final type = surfaceApiValue(surface);
        final form = FormData.fromMap({
          'surface_type': type,
          'file': await MultipartFile.fromFile(
            filePath,
            filename: '$type.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
          'lighting_score': lightingScore,
          'blur_score': blurScore,
          'quality_passed': qualityPassed,
          'skip_validation': skipValidation,
        });
        await _dio.post<dynamic>(
          '/assessments/$assessmentId/images',
          data: form,
          onSendProgress: onProgress,
        );
      });

  /// DELETE /assessments/{id}/images/{surface_type} (FR-1.25: delete a
  /// captured photo before submission). Needs the matching backend route.
  Future<void> deleteImage({required String assessmentId, required BodySurface surface}) =>
      _guard(() async {
        await _dio.delete<dynamic>('/assessments/$assessmentId/images/${surfaceApiValue(surface)}');
      });

  /// DELETE /assessments/{id}: draft = permanently deleted, completed = hidden.
  Future<void> delete(String assessmentId) => _guard(() async {
        await _dio.delete<dynamic>('/assessments/$assessmentId');
      });
}
