import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/core/services/auth_session.dart';
import 'package:glance_app/core/services/biometric_service.dart';
import 'package:glance_app/core/services/google_auth_service.dart';
import 'package:glance_app/core/services/push_notification_service.dart';
import 'package:glance_app/core/theme/app_theme.dart';
import 'package:glance_app/features/assessment/data/draft_sync.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';
import 'package:glance_app/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:glance_app/features/auth/presentation/pages/login_page.dart';
import 'package:glance_app/features/auth/presentation/pages/onboarding_page.dart';
import 'package:glance_app/features/auth/presentation/pages/post_login_loading_page.dart';
import 'package:glance_app/features/auth/presentation/pages/reset_password_page.dart';
import 'package:glance_app/features/auth/presentation/pages/signup_page.dart';
import 'package:glance_app/features/auth/presentation/pages/splash_page.dart';
import 'package:glance_app/features/auth/presentation/pages/verify_email_page.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/session_timeout_dialog.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

void _toast(String message) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Same steps after ANY successful login (password or fingerprint).
void _enterApp() {
  // UC 21 alt flow: logging in within 30 days cancels a pending deletion.
  if (DemoStore.I.cancelPendingDeletion()) {
    _toast('Welcome back! Your account deletion has been cancelled.');
  }
  navigatorKey.currentState?.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const PostLoginLoadingPage()),
    (route) => false,
  );
}

/// Rebuilds server-side drafts after login (FR-1.49). Tests swap it out.
Future<void> Function() restoreDrafts = () => DraftSync().restore();

/// GET /me, show the real clinician on the dashboard, then enter the app.
Future<void> _loadProfileAndEnter(AuthRemoteDataSource auth) async {
  final me = await auth.me();
  DemoStore.I.applyServerProfile(me);
  AuthSession.I.markLoggedIn();
  // In the background: the dashboard opens right away, drafts appear when loaded.
  unawaited(restoreDrafts().catchError((Object _) {}));
  // FR-1.18.3: register this phone for "screening complete" pushes.
  unawaited(PushNotificationService.I.registerDevice());
  _enterApp();
}

String _wait(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

void _handleLoginError(ApiException e, String email) {
  if (e.statusCode == 423) {
    final s = e.retryAfterSeconds;
    _toast(s != null
        ? 'Account locked after 3 wrong passwords. Try again in ${_wait(s)}.'
        : e.message);
  } else if (e.statusCode == 403 && (e.serverText ?? e.message).toLowerCase().contains('verif')) {
    _toast('Please verify your email first.');
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => buildVerifyPage(email, sendCodeOnOpen: true)),
    );
  } else {
    _toast(e.message);
  }
}

/// "Continue with Google" from Login OR Signup (FR-1.1, FR-1.3, FR-1.4).
///
/// 1. Google account sheet -> ID token (cancel = nothing happens, TC2).
/// 2. POST /auth/google -> logged in, or a 6-digit code is e-mailed.
/// 3. Code screen -> POST /auth/google/verify -> tokens -> dashboard.
///    A wrong / expired code never creates the account (TC3, TC4).
Future<void> continueWithGoogle({GoogleAuthService? google, AuthRemoteDataSource? api}) async {
  final auth = api ?? AuthRemoteDataSource();
  final String? idToken;
  try {
    idToken = await (google ?? GoogleAuthService()).getIdToken();
  } on GoogleAuthFailure catch (e) {
    _toast(e.message);
    return;
  } catch (_) {
    _toast('Google sign-in failed. Please try again.');
    return;
  }
  if (idToken == null) {
    _toast('Google sign-in was cancelled.');
    return;
  }
  try {
    final outcome = await auth.googleSignIn(idToken: idToken);
    if (!outcome.needsVerification) {
      await _loadProfileAndEnter(auth);
      return;
    }
    final email = outcome.email!;
    _toast('Enter the 6-digit code sent to $email.');
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => buildGoogleVerifyPage(email, auth: auth)),
    );
  } on ApiException catch (e) {
    _toast(e.message);
  }
}

/// Same 6-digit screen as e-mail sign-up, wired to the Google endpoints.
Widget buildGoogleVerifyPage(String email, {AuthRemoteDataSource? auth}) {
  final api = auth ?? AuthRemoteDataSource();
  return VerifyEmailPage(
    email: email,
    title: 'Confirm your Google account',
    verifyCode: (e, code) => api.verifyGoogle(email: e, code: code),
    resendCode: (e) => api.resendGoogleCode(email: e),
    onVerified: () async {
      try {
        await _loadProfileAndEnter(api);
      } on ApiException catch (e) {
        _toast(e.message);
      }
    },
  );
}

/// Login screen wired to POST /v1/auth/login.
Widget buildLoginPage({String? prefillEmail}) {
  final biometric = BiometricService();
  final auth = AuthRemoteDataSource();
  final remembered = AuthSession.I.rememberedEmail;
  return LoginPage(
    initialEmail: prefillEmail ?? remembered,
    initialRememberMe: remembered != null,
    onGoogleLogin: continueWithGoogle,
    onForgotPassword: () => navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => buildForgotPasswordPage(initialEmail: prefillEmail ?? remembered),
      ),
    ),
    onLogin: (email, password, rememberMe) async {
      try {
        await auth.login(email: email, password: password);
        // FR-1.5: remember ONLY the e-mail, never the login.
        await AuthSession.I.setRememberedEmail(rememberMe ? email : null);
        await _loadProfileAndEnter(auth);
      } on ApiException catch (e) {
        _handleLoginError(e, email);
      }
    },
    // The fingerprint button appears only if it is on in Profile, the phone
    // has an enrolled fingerprint AND a refresh token is still saved.
    canUseBiometric: () async =>
        DemoStore.I.biometricEnabled &&
        await AuthSession.I.hasSavedSession() &&
        await biometric.isAvailable(),
    onBiometricLogin: () async {
      final bool ok = await biometric.authenticate(reason: 'Sign in to GLANCE');
      if (!ok) {
        _toast('Fingerprint not recognized. Please sign in with your password.');
        return;
      }
      // Fingerprint never leaves the phone: it only unlocks the saved refresh
      // token, which the server exchanges for a new access token.
      final refreshed = await DioClient.I.refreshSession();
      if (!refreshed) {
        _toast('Session expired. Please sign in with your password.');
        return;
      }
      try {
        await _loadProfileAndEnter(auth);
      } on ApiException catch (e) {
        _toast(e.message);
      }
    },
  );
}

/// Signup screen wired to POST /v1/auth/signup.
Widget buildSignupPage() {
  final auth = AuthRemoteDataSource();
  return SignupPage(
    onGoogleSignUp: continueWithGoogle,
    onSignUp: (fullName, email, password) async {
      try {
        await auth.signUp(fullName: fullName, email: email, password: password);
        _toast('Account created. Enter the 6-digit code sent to your email.');
        navigatorKey.currentState?.push(
          MaterialPageRoute<void>(builder: (_) => buildVerifyPage(email)),
        );
      } on ApiException catch (e) {
        _toast(e.message);
      }
    },
  );
}

/// 6-digit verification screen; on success go to Login.
Widget buildVerifyPage(String email, {bool sendCodeOnOpen = false}) {
  return VerifyEmailPage(
    email: email,
    sendCodeOnOpen: sendCodeOnOpen,
    onVerified: () {
      _toast('Email verified. You can now sign in.');
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => buildLoginPage(prefillEmail: email)),
        (route) => route.isFirst,
      );
    },
  );
}

/// Step 1 of "Forgot password": ask for the e-mail, server sends a 6-digit code.
Widget buildForgotPasswordPage({String? initialEmail}) {
  return ForgotPasswordPage(
    initialEmail: initialEmail,
    onCodeSent: (email) {
      navigatorKey.currentState?.push(
        MaterialPageRoute<void>(builder: (_) => buildResetPasswordPage(email)),
      );
    },
  );
}

/// Step 2: code + new password. On success go back to Login.
Widget buildResetPasswordPage(String email) {
  return ResetPasswordPage(
    email: email,
    onReset: () {
      _toast('Password reset. Sign in with your new password.');
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => buildLoginPage(prefillEmail: email)),
        (route) => route.isFirst,
      );
    },
  );
}

class GlanceApp extends StatefulWidget {
  const GlanceApp({super.key});

  @override
  State<GlanceApp> createState() => _GlanceAppState();
}

class _GlanceAppState extends State<GlanceApp> {
  @override
  void initState() {
    super.initState();
    // Session expired / inactivity logout: back to Login with a message.
    AuthSession.I.onSessionEnded = (message) {
      DemoStore.I.reset();
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => buildLoginPage()),
        (route) => false,
      );
      _toast(message);
    };
    // FR-1.18.2: push while the app is open on another screen -> in-app alert.
    PushNotificationService.I.onInAppAlert = (title, body, assessmentId) {
      messengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('$title\n$body'),
          duration: const Duration(seconds: 6),
          action: assessmentId == null
              ? null
              : SnackBarAction(label: 'View', onPressed: () => _openResult(assessmentId)),
        ));
    };
    // Tapping the system notification opens that result.
    PushNotificationService.I.onOpenResult = _openResult;
  }

  void _openResult(String assessmentId) {
    if (!AuthSession.I.loggedIn) return;
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => ResultsPage(assessmentId: assessmentId, readOnly: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GLANCE',
      theme: AppTheme.light,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      builder: (context, child) =>
          SessionGuard(navigatorKey: navigatorKey, child: child ?? const SizedBox.shrink()),
      home: SplashPage(
        child: OnboardingPage(
          onLogin: () => navigatorKey.currentState?.push(
            MaterialPageRoute<void>(builder: (_) => buildLoginPage()),
          ),
          onSignup: () => navigatorKey.currentState?.push(
            MaterialPageRoute<void>(builder: (_) => buildSignupPage()),
          ),
        ),
      ),
    );
  }
}
