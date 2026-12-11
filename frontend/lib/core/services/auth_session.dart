import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/core/services/google_auth_service.dart';
import 'package:glance_app/core/services/push_notification_service.dart';
import 'package:glance_app/core/storage/secure_storage_service.dart';

/// Who is logged in right now + the e-mail for "Remember me".
class AuthSession extends ChangeNotifier {
  AuthSession._();
  static final AuthSession I = AuthSession._();

  bool loggedIn = false;

  /// FR-1.5: only the e-mail is remembered. It never skips the login.
  String? rememberedEmail;

  /// Set by app.dart: shows the message and sends the user to the Login screen.
  void Function(String message)? onSessionEnded;

  Future<void> load() async {
    rememberedEmail = await SecureStorageService.I.rememberedEmail();
  }

  Future<void> setRememberedEmail(String? email) async {
    rememberedEmail = email;
    await SecureStorageService.I.saveRememberedEmail(email);
  }

  /// True when a refresh token is stored (used by fingerprint unlock).
  Future<bool> hasSavedSession() async =>
      (await SecureStorageService.I.refreshToken()) != null;

  void markLoggedIn() {
    loggedIn = true;
    notifyListeners();
  }

  /// Logout (FR-1.7) or expiry. [revoke] tells the server to kill the refresh
  /// token first. [message] (if any) is shown on the Login screen.
  Future<void> endSession({required bool revoke, String? message}) async {
    if (revoke) {
      // Stop pushes to this phone while the access token still works.
      await PushNotificationService.I.unregisterDevice();
      final refresh = await SecureStorageService.I.refreshToken();
      if (refresh != null) {
        try {
          await DioClient.I.dio.post<dynamic>(
            '/auth/logout',
            data: {'refresh_token': refresh},
            options: Options(extra: const {'retried': true}),
          );
        } catch (_) {
          // Even if the server is unreachable we still clear the phone.
        }
      }
    } else if (!loggedIn) {
      return; // already ended (several requests failed at once)
    }
    await SecureStorageService.I.clearTokens();
    // Forget the Google account too, so the next "Continue with Google"
    // shows the account chooser instead of silently re-using it.
    if (revoke) await GoogleAuthService().signOut();
    loggedIn = false;
    notifyListeners();
    if (message != null) onSessionEnded?.call(message);
  }
}
