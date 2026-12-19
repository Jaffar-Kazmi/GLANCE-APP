import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/auth/data/models/clinician_model.dart';

/// Profile endpoints (FR-1.15 to FR-1.20). Throws [ApiException] on any failure.
class ProfileRemoteDataSource {
  ProfileRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  /// PATCH /me (FR-1.17, FR-1.18). Only the fields given are sent.
  /// Empty strings clear phone / designation / institution on the server.
  Future<ClinicianModel> updateProfile({
    String? fullName,
    String? phone,
    String? designation,
    String? institution,
    bool? completionAlerts,
    bool? draftReminders,
  }) =>
      _guard(() async {
        final body = <String, dynamic>{
          if (fullName != null) 'full_name': fullName,
          if (phone != null) 'phone': phone,
          if (designation != null) 'designation': designation,
          if (institution != null) 'institution': institution,
          if (completionAlerts != null) 'push_enabled': completionAlerts,
          if (draftReminders != null) 'draft_reminders_enabled': draftReminders,
        };
        final res = await _dio.patch<dynamic>('/me', data: body);
        return ClinicianModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });

  /// POST /auth/change-password (FR-1.15). The server checks the current
  /// password, strength (FR-1.13) and "not the same as old" (FR-1.14), then
  /// revokes every refresh token, so the app must sign in again afterwards.
  Future<void> changePassword({required String currentPassword, required String newPassword}) =>
      _guard(() async {
        await _dio.post<dynamic>('/auth/change-password', data: {
          'current_password': currentPassword,
          'new_password': newPassword,
        });
      });

  /// DELETE /me (FR-1.19, FR-1.20): deactivates now, purged after 30 days
  /// without a login. [password] is required for accounts that have one.
  Future<void> requestAccountDeletion({String? password}) => _guard(() async {
        await _dio.delete<dynamic>('/me', data: {if (password != null) 'password': password});
      });
}
