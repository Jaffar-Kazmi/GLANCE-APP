import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:glance_app/core/config/google_config.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Thrown when Google Sign-In fails for a reason OTHER than the user
/// cancelling (bad client ID / SHA-1, no Play Services, network...).
class GoogleAuthFailure implements Exception {
  const GoogleAuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Opens the Google account sheet and returns the Google **ID token**, which
/// the backend verifies (`POST /auth/google`). Returns null when the user
/// cancels or denies access (FR-1.1 test case TC2: no account is created).
class GoogleAuthService {
  GoogleAuthService({GoogleSignIn? signIn}) : _signIn = signIn ?? GoogleSignIn.instance;

  final GoogleSignIn _signIn;
  static Future<void>? _init;

  Future<void> _ensureInitialized() => _init ??= _signIn.initialize(
        clientId: !kIsWeb && Platform.isIOS && GoogleConfig.iosClientId.isNotEmpty
            ? GoogleConfig.iosClientId
            : null,
        serverClientId: GoogleConfig.serverClientId.isEmpty ? null : GoogleConfig.serverClientId,
      );

  Future<String?> getIdToken() async {
    if (!GoogleConfig.isConfigured) {
      throw const GoogleAuthFailure(
        'Google sign-in is not configured. Build the app with '
        '--dart-define=GOOGLE_SERVER_CLIENT_ID=<web client id>.',
      );
    }
    try {
      await _ensureInitialized();
      if (!_signIn.supportsAuthenticate()) {
        throw const GoogleAuthFailure('Google sign-in is not supported on this device.');
      }
      // Sign out first so the account chooser always appears (lets the
      // clinician pick a different Google account every time).
      await _signIn.signOut().catchError((Object _) {});
      final account = await _signIn.authenticate(scopeHint: const ['email', 'profile']);
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw const GoogleAuthFailure(
          'Google did not return an ID token. Check GOOGLE_SERVER_CLIENT_ID (Web client ID).',
        );
      }
      return token;
    } on GoogleSignInException catch (e) {
      switch (e.code) {
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.interrupted:
          return null; // user closed the sheet / denied access
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          _init = null; // allow a retry after fixing the config
          throw GoogleAuthFailure(
            'Google sign-in is misconfigured (client ID / SHA-1). ${e.description ?? ''}'.trim(),
          );
        default:
          throw GoogleAuthFailure(e.description ?? 'Google sign-in failed. Please try again.');
      }
    }
  }

  /// Called on logout so the next "Continue with Google" shows the chooser.
  Future<void> signOut() async {
    try {
      await _ensureInitialized();
      await _signIn.signOut();
    } catch (_) {}
  }
}
