// Tables 3.8 / 3.10: "Continue with Google" end-to-end on the client.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/app.dart';
import 'package:glance_app/core/services/google_auth_service.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';

import '../helpers/fake_dio.dart';

class FakeGoogle extends GoogleAuthService {
  FakeGoogle(this.result, {this.error});
  final String? result;
  final GoogleAuthFailure? error;
  @override
  Future<String?> getIdToken() async {
    if (error != null) throw error!;
    return result;
  }
}

/// Runs [f] while pumping, so Dio's internal timers can fire in fake-async.
Future<void> _drive(WidgetTester tester, Future<void> f) async {
  var done = false;
  f.whenComplete(() => done = true);
  for (var i = 0; i < 50 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await f;
}

Widget _host() => MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      home: const Scaffold(body: Text('login')),
    );

void main() {
  testWidgets('TC2: cancelled Google sheet -> no backend call, message shown', (tester) async {
    await tester.pumpWidget(_host());
    final a = <FakeAdapter>[];
    final api = AuthRemoteDataSource(dio: fakeDio((o) => (status: 200, body: {}), capture: a));
    await continueWithGoogle(google: FakeGoogle(null), api: api);
    await tester.pump();
    expect(a.single.calls, isEmpty);
    expect(find.text('Google sign-in was cancelled.'), findsOneWidget);
  });

  testWidgets('misconfigured client ID is reported clearly', (tester) async {
    await tester.pumpWidget(_host());
    final api = AuthRemoteDataSource(dio: fakeDio((o) => (status: 200, body: {})));
    await continueWithGoogle(
      google: FakeGoogle(null, error: const GoogleAuthFailure('Google sign-in is misconfigured (client ID / SHA-1).')),
      api: api,
    );
    await tester.pump();
    expect(find.textContaining('misconfigured'), findsOneWidget);
  });

  testWidgets('Sign-up TC1: 202 opens the 6-digit code screen for that e-mail', (tester) async {
    await tester.pumpWidget(_host());
    final api = AuthRemoteDataSource(
      dio: fakeDio((o) => (status: 202, body: {'status': 'verification_required', 'email': 'doc@gmail.com'})),
    );
    await _drive(tester, continueWithGoogle(google: FakeGoogle('id-token'), api: api));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Confirm your Google account'), findsOneWidget);
    expect(find.textContaining('doc@gmail.com'), findsWidgets);
    // leave the page so its 60 s resend timer is disposed
    navigatorKey.currentState!.pop();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('backend error (invalid token) is shown, no navigation', (tester) async {
    await tester.pumpWidget(_host());
    final api = AuthRemoteDataSource(
      dio: fakeDio((o) => (status: 401, body: {'detail': {'code': 'google_token_invalid', 'message': 'Google sign-in could not be verified.'}})),
    );
    await _drive(tester, continueWithGoogle(google: FakeGoogle('id-token'), api: api));
    await tester.pump();
    expect(find.text('Google sign-in could not be verified. Please try again.'), findsOneWidget);
    expect(find.text('login'), findsOneWidget);
  });
}
