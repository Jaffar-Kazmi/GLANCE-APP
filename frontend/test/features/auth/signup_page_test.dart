import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/auth/presentation/pages/signup_page.dart';
import 'package:glance_app/shared/widgets/app_checkbox.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/test_helpers.dart';

Finder get _createButton => find.widgetWithText(PrimaryButton, 'Create account');
Finder get _name => find.byType(TextFormField).at(0);
Finder get _email => find.byType(TextFormField).at(1);
Finder get _password => find.byType(TextFormField).at(2);
Finder get _confirm => find.byType(TextFormField).at(3);

const _weakMessage =
    'Use 8+ characters with upper and lower case letters, a number and a symbol (e.g. @ # !)';

class _Call {
  _Call(this.name, this.email, this.password);
  final String name;
  final String email;
  final String password;
}

Future<List<_Call>> _pumpSignup(WidgetTester tester) async {
  final calls = <_Call>[];
  await pumpPage(
    tester,
    SignupPage(onSignUp: (n, e, p) async => calls.add(_Call(n, e, p))),
  );
  return calls;
}

Future<void> _fillValid(WidgetTester tester) async {
  await tester.enterText(_name, 'Dr Ayesha Khan');
  await tester.enterText(_email, 'clinician01@gmail.com');
  await tester.enterText(_password, 'Glance@2026');
  await tester.enterText(_confirm, 'Glance@2026');
  await tester.pump();
}

void main() {
  group('Sign up: validation', () {
    testWidgets('empty form shows all errors and the terms error', (tester) async {
      final calls = await _pumpSignup(tester);

      await tapButton(tester, _createButton);

      expect(find.text('Enter your full name'), findsOneWidget);
      expect(find.text('Enter your email address'), findsOneWidget);
      expect(find.text('Create a password'), findsOneWidget);
      expect(find.text('Re-enter your password'), findsOneWidget);
      expect(find.text('Accept the terms to create your account'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('one character name is too short', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);
      await tester.enterText(_name, 'A');
      await tapCheckbox(tester, find.byType(AppCheckbox));

      await tapButton(tester, _createButton);

      expect(find.text('Your name looks too short'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('invalid email is rejected', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);
      await tester.enterText(_email, 'clinician01@');
      await tapCheckbox(tester, find.byType(AppCheckbox));

      await tapButton(tester, _createButton);

      expect(find.text('Enter a valid email, like name@hospital.com'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('weak password is rejected', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);
      await tester.enterText(_password, 'abc123');
      await tester.enterText(_confirm, 'abc123');
      await tapCheckbox(tester, find.byType(AppCheckbox));

      await tapButton(tester, _createButton);

      expect(find.text(_weakMessage), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('confirm password that does not match is rejected', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);
      await tester.enterText(_confirm, 'Glance@2027');
      await tapCheckbox(tester, find.byType(AppCheckbox));

      await tapButton(tester, _createButton);

      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('valid form but terms not accepted: not submitted', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);

      await tapButton(tester, _createButton);

      expect(find.text('Accept the terms to create your account'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('terms error goes away after ticking the checkbox', (tester) async {
      await _pumpSignup(tester);
      await _fillValid(tester);
      await tapButton(tester, _createButton);
      expect(find.text('Accept the terms to create your account'), findsOneWidget);

      await tapCheckbox(tester, find.byType(AppCheckbox));

      expect(find.text('Accept the terms to create your account'), findsNothing);
    });
  });

  group('Sign up: submit', () {
    testWidgets('valid form with terms accepted calls onSignUp once', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);
      await tapCheckbox(tester, find.byType(AppCheckbox));

      await tapButton(tester, _createButton);

      expect(calls.length, 1);
      expect(calls.single.name, 'Dr Ayesha Khan');
      expect(calls.single.email, 'clinician01@gmail.com');
      expect(calls.single.password, 'Glance@2026');
    });

    testWidgets('spaces around name and email are removed', (tester) async {
      final calls = await _pumpSignup(tester);
      await _fillValid(tester);
      await tester.enterText(_name, '  Dr Ayesha Khan  ');
      await tester.enterText(_email, '  clinician01@gmail.com ');
      await tapCheckbox(tester, find.byType(AppCheckbox));

      await tapButton(tester, _createButton);

      expect(calls.single.name, 'Dr Ayesha Khan');
      expect(calls.single.email, 'clinician01@gmail.com');
    });
  });
}
