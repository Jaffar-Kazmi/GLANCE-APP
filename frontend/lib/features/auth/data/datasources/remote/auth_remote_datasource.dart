import 'dart:io';

import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/core/storage/secure_storage_service.dart';
import 'package:glance_app/features/auth/data/models/clinician_model.dart';

/// Auth endpoints (guide, Step 2). Throws [ApiException] on any failure.
class AuthRemoteDataSource {
  AuthRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  /// POST /auth/signup -> 201. Backend then e-mails a 6-digit code.
  Future<void> signUp({
    required String fullName,
    required String email,
    required String password,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>('/auth/signup', data: {
          'full_name': fullName,
          'email': email,
          'password': password,
        });
      });

  /// POST /auth/verify-email (code lives 10 min, max 5 wrong tries).
  Future<void> verifyEmail({required String email, required String code}) =>
      _guard(() async {
        await _dio.post<dynamic>('/auth/verify-email', data: {'email': email, 'code': code});
      });

  /// POST /auth/resend-code (UI enforces the 60 s cooldown).
  Future<void> resendCode({required String email}) => _guard(() async {
        await _dio.post<dynamic>('/auth/resend-code', data: {'email': email});
      });

  /// POST /auth/forgot-password. Backend e-mails a 6-digit reset code
  /// (same rules as verify: 10 min expiry). The server should answer 200 even
  /// when the e-mail is unknown, so we never reveal which e-mails exist.
  Future<void> forgotPassword({required String email}) => _guard(() async {
        await _dio.post<dynamic>('/auth/forgot-password', data: {'email': email});
      });

  /// POST /auth/reset-password with the e-mailed code and the new password.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>('/auth/reset-password', data: {
          'email': email,
          'code': code,
          'new_password': newPassword,
        });
      });

  /// POST /auth/login. Saves access + refresh token in secure storage.
  Future<void> login({required String email, required String password}) =>
      _guard(() async {
        final res = await _dio.post<dynamic>('/auth/login', data: {
          'email': email,
          'password': password,
          'device_name': 'GLANCE app (${Platform.operatingSystem})',
        });
        final data = Map<String, dynamic>.from(res.data as Map);
        await SecureStorageService.I.saveTokens(
          access: data['access_token'] as String,
          refresh: data['refresh_token'] as String?,
        );
      });

  /// POST /auth/google with the Google ID token (FR-1.1, FR-1.3, FR-1.4).
  ///
  /// The backend verifies the token's signature + audience, then answers:
  ///  * 200 `{access_token, refresh_token}`: verified account, logged in.
  ///  * 202 `{status: "verification_required", email}`: a 6-digit code was
  ///    e-mailed (new Google account, or login that requires the code).
  ///    No account is created until [verifyGoogle] succeeds.
  Future<GoogleAuthOutcome> googleSignIn({required String idToken}) => _guard(() async {
        final res = await _dio.post<dynamic>('/auth/google', data: {
          'id_token': idToken,
          'device_name': 'GLANCE app (${Platform.operatingSystem})',
        });
        final data = Map<String, dynamic>.from(res.data as Map);
        final access = data['access_token'];
        if (access is String && access.isNotEmpty) {
          await SecureStorageService.I.saveTokens(
            access: access,
            refresh: data['refresh_token'] as String?,
          );
          return const GoogleAuthOutcome.loggedIn();
        }
        final email = data['email']?.toString() ?? '';
        if (email.isEmpty) {
          throw ApiException('Unexpected answer from the server. Please try again.');
        }
        return GoogleAuthOutcome.verificationRequired(email);
      });

  /// POST /auth/google/verify: 6-digit code for a Google sign-up / sign-in.
  /// Success creates/activates the account and returns tokens.
  Future<void> verifyGoogle({required String email, required String code}) => _guard(() async {
        final res = await _dio.post<dynamic>('/auth/google/verify', data: {'email': email, 'code': code});
        final data = Map<String, dynamic>.from(res.data as Map);
        await SecureStorageService.I.saveTokens(
          access: data['access_token'] as String,
          refresh: data['refresh_token'] as String?,
        );
      });

  /// POST /auth/google/resend: new code for a pending Google verification.
  Future<void> resendGoogleCode({required String email}) => _guard(() async {
        await _dio.post<dynamic>('/auth/google/resend', data: {'email': email});
      });

  /// GET /me (protected).
  Future<ClinicianModel> me() => _guard(() async {
        final res = await _dio.get<dynamic>('/me');
        return ClinicianModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });
}

/// What happened after `POST /auth/google`.
class GoogleAuthOutcome {
  const GoogleAuthOutcome.loggedIn()
      : needsVerification = false,
        email = null;
  const GoogleAuthOutcome.verificationRequired(String this.email) : needsVerification = true;

  final bool needsVerification;

  /// Inbox the code was sent to (only when [needsVerification]).
  final String? email;
}
