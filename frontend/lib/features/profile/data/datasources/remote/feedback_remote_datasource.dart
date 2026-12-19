import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';

/// POST /feedback (FR-1.54, FR-1.55): message + optional screenshot, multipart.
class FeedbackRemoteDataSource {
  FeedbackRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  /// The server has one feedback table, so the kind travels as a prefix.
  static String messageFor(FeedbackReport r) =>
      r.kind == FeedbackKind.bug ? '[Bug report] ${r.message}' : r.message;

  Future<void> submit(FeedbackReport report) async {
    try {
      final form = FormData.fromMap({
        'message': messageFor(report),
        if (report.kind == FeedbackKind.bug && report.screenshotPath != null)
          'screenshot': await MultipartFile.fromFile(
            report.screenshotPath!,
            filename: 'screenshot${_ext(report.screenshotPath!)}',
          ),
      });
      await _dio.post<dynamic>('/feedback', data: form);
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  static String _ext(String path) {
    final i = path.lastIndexOf('.');
    return i < 0 ? '.jpg' : path.substring(i);
  }
}
