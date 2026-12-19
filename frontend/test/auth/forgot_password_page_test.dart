// Table 3.14 (Forgot password), step 1 screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/auth/data/datasources/remote/auth_remote_datasource.dart';
import 'package:glance_app/features/auth/presentation/pages/forgot_password_page.dart';

import '../helpers/fake_dio.dart';

void main() {
  testWidgets('empty / invalid e-mail never calls the server', (tester) async {
    final a = <FakeAdapter>[];
    String? sentTo;
    await tester.pumpWidget(MaterialApp(
      home: ForgotPasswordPage(
        auth: AuthRemoteDataSource(dio: fakeDio((o) => (status: 200, body: {}), capture: a)),
        onCodeSent: (e) => sentTo = e,
      ),
    ));
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(find.text('Enter your email address'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'clinician01@');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(a.single.calls, isEmpty);
    expect(sentTo, isNull);
  });

  testWidgets('valid e-mail sends the code and moves on (FR-1.9/1.10)', (tester) async {
    String? sentTo;
    await tester.pumpWidget(MaterialApp(
      home: ForgotPasswordPage(
        auth: AuthRemoteDataSource(dio: fakeDio((o) => (status: 200, body: {'message': 'ok'}))),
        onCodeSent: (e) => sentTo = e,
      ),
    ));
    await tester.enterText(find.byType(TextFormField), ' clinician01@gmail.com ');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(sentTo, 'clinician01@gmail.com');
  });

  testWidgets('429 rate limit message is shown', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ForgotPasswordPage(
        auth: AuthRemoteDataSource(
          dio: fakeDio((o) => (status: 429, body: {'detail': {'code': 'resend_too_soon', 'message': 'Please wait 40 seconds before requesting a new code.'}})),
        ),
        onCodeSent: (_) {},
      ),
    ));
    await tester.enterText(find.byType(TextFormField), 'clinician01@gmail.com');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Please wait 40 seconds'), findsOneWidget);
  });
}
