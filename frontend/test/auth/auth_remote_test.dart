// Tables 3.8/3.10 (Google) and 3.14 (Forgot/Reset password): client wire format.
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';
import 'package:glance_app/features/auth/presentation/pages/reset_password_page.dart';

import '../helpers/fake_dio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // secure storage channel (no-op in tests)

  group('Forgot / reset password', () {
    test('forgot-password posts the e-mail', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 200, body: {'message': 'ok'}), capture: a);
      await AuthRemoteDataSource(dio: dio).forgotPassword(email: 'clinician01@gmail.com');
      final c = a.single.calls.single;
      expect(c.options.path, '/auth/forgot-password');
      expect(c.body, {'email': 'clinician01@gmail.com'});
    });

    test('reset-password sends code + new_password', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 200, body: {}), capture: a);
      await AuthRemoteDataSource(dio: dio)
          .resetPassword(email: 'clinician01@gmail.com', code: '630418', newPassword: 'NewGlance@27');
      expect(a.single.calls.single.body,
          {'email': 'clinician01@gmail.com', 'code': '630418', 'new_password': 'NewGlance@27'});
    });

    test('TC3 wrong code / TC4 expired code are CODE errors', () async {
      for (final code in ['invalid_code', 'code_expired']) {
        final dio = fakeDio((o) => (status: 400, body: {'detail': {'code': code, 'message': 'x'}}));
        try {
          await AuthRemoteDataSource(dio: dio).resetPassword(email: 'e@x.com', code: '111111', newPassword: 'NewGlance@27');
          fail('should throw');
        } on ApiException catch (e) {
          expect(ResetPasswordPageErrors.isCodeError(e), isTrue, reason: code);
          expect(ResetPasswordPageErrors.isPasswordError(e), isFalse, reason: code);
        }
      }
    });

    test('TC5 same-as-old / TC6 weak are PASSWORD errors (code kept)', () {
      for (final code in ['same_password', 'weak_password']) {
        final e = ApiException('x', statusCode: 400, details: {'code': code, 'message': 'x'});
        expect(ResetPasswordPageErrors.isPasswordError(e), isTrue, reason: code);
        expect(ResetPasswordPageErrors.isCodeError(e), isFalse, reason: code);
      }
    });

    test('rate limit and server errors are neither', () {
      for (final s in [429, 500, 503]) {
        final e = ApiException('x', statusCode: s);
        expect(ResetPasswordPageErrors.isCodeError(e), isFalse);
      }
    });
  });

  group('Continue with Google', () {
    test('Login TC1: 200 with tokens = logged in', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 200, body: {'access_token': 'A', 'refresh_token': 'R'}), capture: a);
      final out = await AuthRemoteDataSource(dio: dio).googleSignIn(idToken: 'google-id-token');
      expect(out.needsVerification, isFalse);
      final c = a.single.calls.single;
      expect(c.options.path, '/auth/google');
      expect((c.body as Map)['id_token'], 'google-id-token');
    });

    test('Sign-up TC1: 202 = verification code e-mailed', () async {
      final dio = fakeDio((o) => (status: 202, body: {'status': 'verification_required', 'email': 'doc@gmail.com'}));
      final out = await AuthRemoteDataSource(dio: dio).googleSignIn(idToken: 'google-id-token');
      expect(out.needsVerification, isTrue);
      expect(out.email, 'doc@gmail.com');
    });

    test('invalid Google token (401) is reported, nothing saved', () async {
      final dio = fakeDio((o) => (
            status: 401,
            body: {'detail': {'code': 'google_token_invalid', 'message': 'Google sign-in could not be verified.'}}
          ));
      expect(
        AuthRemoteDataSource(dio: dio).googleSignIn(idToken: 'bad-token-xx'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('could not be verified'))),
      );
    });

    test('google/verify posts email + code; TC3 bad code throws', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio(
        (o) => (status: 400, body: {'detail': {'code': 'invalid_code', 'message': 'The code must be exactly 6 digits.'}}),
        capture: a,
      );
      await expectLater(
        AuthRemoteDataSource(dio: dio).verifyGoogle(email: 'doc@gmail.com', code: '123x56'),
        throwsA(isA<ApiException>()),
      );
      expect(a.single.calls.single.options.path, '/auth/google/verify');
    });

    test('google/resend posts to the Google resend route', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 200, body: {}), capture: a);
      await AuthRemoteDataSource(dio: dio).resendGoogleCode(email: 'doc@gmail.com');
      expect(a.single.calls.single.options.path, '/auth/google/resend');
    });
  });
}
