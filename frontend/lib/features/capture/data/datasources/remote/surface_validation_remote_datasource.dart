import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/assessment/data/models/assessment_model.dart';
import 'package:glance_app/features/capture/data/models/surface_validation_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// Option A: server-side pre-check of ONE captured photo, before upload.
///
/// `POST /assessments/validate-surface` (Bearer token added by the Dio
/// interceptor), multipart: `surface_type` + `file` (JPEG/PNG).
/// The ONNX model runs on the backend only; nothing runs on the phone.
class SurfaceValidationRemoteDataSource {
  SurfaceValidationRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<SurfaceValidationResult> validate({
    required BodySurface surface,
    required String filePath,
  }) async {
    try {
      final type = surfaceApiValue(surface);
      final lower = filePath.toLowerCase();
      final isPng = lower.endsWith('.png');
      final form = FormData.fromMap({
        'surface_type': type,
        'file': await MultipartFile.fromFile(
          filePath,
          filename: '$type.${isPng ? 'png' : 'jpg'}',
          contentType: DioMediaType('image', isPng ? 'png' : 'jpeg'),
        ),
      });
      final res = await _dio.post<dynamic>('/assessments/validate-surface', data: form);
      return SurfaceValidationResult.fromJson(Map<String, dynamic>.from(res.data as Map));
    } on DioException catch (e) {
      final api = toApiException(e);
      // Some backends answer the pre-check with 422 instead of is_valid=false.
      final rejection = SurfaceValidationResult.fromRejection(api);
      if (rejection != null) return rejection;
      throw api;
    }
  }
}
