import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/auth/presentation/pages/login_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';
import 'package:glance_app/shared/widgets/password_field.dart';

import '../../helpers/test_helpers.dart';

Finder get _signInButton => find.widgetWithText(PrimaryButton, 'Sign in');
Finder get _emailField => find.byType(TextFormField).at(0);
Finder get _passwordField => find.byType(TextFormField).at(1);

Future<void> _pumpLogin(
  WidgetTester tester, {
  String? initialEmail,
  bool initialRememberMe = false,
  Future<void> Function(String email, String password, bool rememberMe)? onLogin,
  VoidCallback? onForgotPassword,
  Future<bool> Function()? canUseBiometric,
  Future<void> Function()? onBiometricLogin,
}) {
  return pumpPage(
    tester,
    LoginPage(
      initialEmail: initialEmail,
      initialRememberMe: initialRememberMe,
      onLogin: onLogin,
      onForgotPassword: onForgotPassword,
      canUseBiometric: canUseBiometric,
      onBiometricLogin: onBiometricLogin,
    ),
  );
}

void main() {
  group('Login: validation', () {
    testWidgets('empty form shows both errors and does not call onLogin', (tester) async {
      var calls = 0;
      await _pumpLogin(tester, onLogin: (e, p, r) async => calls++);

      await tapButton(tester, _signInButton);
      await tester.pump();

      expect(find.text('Enter your email address'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('email without domain is rejected', (tester) async {
      var calls = 0;
      await _pumpLogin(tester, onLogin: (e, p, r) async => calls++);

      await tester.enterText(_emailField, 'clinician01@');
      await tester.enterText(_passwordField, 'Glance@2026');
      await tapButton(tester, _signInButton);

      expect(find.text('Enter a valid email, like name@hospital.com'), findsOneWidget);
      expect(calls, 0);
    });

    testWidgets('valid email but empty password asks for the password', (tester) async {
      var calls = 0;
      await _pumpLogin(tester, onLogin: (e, p, r) async => calls++);

      await tester.enterText(_emailField, 'clinician01@gmail.com');
      await tapButton(tester, _signInButton);

      expect(find.text('Enter your password'), findsOneWidget);
      expect(find.text('Enter your email address'), findsNothing);
      expect(calls, 0);
    });
  });

  group('Login: submit', () {
    testWidgets('valid details call onLogin with the typed values', (tester) async {
      String? email;
      String? password;
      bool? remember;
      await _pumpLogin(tester, onLogin: (e, p, r) async {
        email = e;
        password = p;
        remember = r;
      });

      await tester.enterText(_emailField, 'clinician01@gmail.com');
      await tester.enterText(_passwordField, 'Glance@2026');
      await tapButton(tester, _signInButton);

      expect(email, 'clinician01@gmail.com');
      expect(password, 'Glance@2026');
      expect(remember, isFalse);
    });

    testWidgets('spaces around the email are removed', (tester) async {
      String? email;
      await _pumpLogin(tester, onLogin: (e, p, r) async => email = e);

      await tester.enterText(_emailField, '  clinician01@gmail.com  ');
      await tester.enterText(_passwordField, 'Glance@2026');
      await tapButton(tester, _signInButton);

      expect(email, 'clinician01@gmail.com');
    });

    testWidgets('a wrong password still reaches onLogin (the server decides)', (tester) async {
      var calls = 0;
      await _pumpLogin(tester, onLogin: (e, p, r) async => calls++);

      await tester.enterText(_emailField, 'clinician01@gmail.com');
      await tester.enterText(_passwordField, 'Wrong@123');
      await tapButton(tester, _signInButton);

      expect(calls, 1);
    });
  });

  group('Login: remember me (FR-1.5)', () {
    testWidgets('remembered email is already filled in', (tester) async {
      await _pumpLogin(tester, initialEmail: 'clinician01@gmail.com', initialRememberMe: true);
      expect(find.text('clinician01@gmail.com'), findsOneWidget);
    });

    testWidgets('email field is empty when nothing was remembered', (tester) async {
      await _pumpLogin(tester);
      final field = tester.widget<TextFormField>(_emailField);
      expect(field.controller?.text ?? field.initialValue ?? '', isEmpty);
    });

    testWidgets('ticking Remember me sends rememberMe = true', (tester) async {
      bool? remember;
      await _pumpLogin(tester, onLogin: (e, p, r) async => remember = r);

      await tester.ensureVisible(find.text('Remember me'));
      await tester.tap(find.text('Remember me'));
      await tester.pump();
      await tester.enterText(_emailField, 'clinician01@gmail.com');
      await tester.enterText(_passwordField, 'Glance@2026');
      await tapButton(tester, _signInButton);

      expect(remember, isTrue);
    });
  });

  group('Login: fingerprint button', () {
    testWidgets('hidden when canUseBiometric is not provided', (tester) async {
      await _pumpLogin(tester);
      expect(find.text('Sign in with fingerprint'), findsNothing);
    });

    testWidgets('hidden when fingerprint unlock is off or unavailable', (tester) async {
      await _pumpLogin(tester, canUseBiometric: () async => false);
      expect(find.text('Sign in with fingerprint'), findsNothing);
    });

    testWidgets('hidden when the check itself fails', (tester) async {
      await _pumpLogin(tester, canUseBiometric: () async => throw Exception('no sensor'));
      expect(find.text('Sign in with fingerprint'), findsNothing);
    });

    testWidgets('shown when fingerprint unlock can be used', (tester) async {
      await _pumpLogin(tester, canUseBiometric: () async => true);
      expect(find.text('Sign in with fingerprint'), findsOneWidget);
    });

    testWidgets('tapping it runs onBiometricLogin once', (tester) async {
      var calls = 0;
      await _pumpLogin(
        tester,
        canUseBiometric: () async => true,
        onBiometricLogin: () async => calls++,
      );

      await tapButton(tester, find.text('Sign in with fingerprint'));
      await tester.pump();

      expect(calls, 1);
    });
  });

  group('Login: other controls', () {
    testWidgets('Forgot password? calls onForgotPassword', (tester) async {
      var calls = 0;
      await _pumpLogin(tester, onForgotPassword: () => calls++);

      await tapButton(tester, find.text('Forgot password?'));

      expect(calls, 1);
    });

    testWidgets('password is hidden and the eye icon shows or hides it', (tester) async {
      await _pumpLogin(tester);

      TextField inner() => tester.widget<TextField>(
            find.descendant(of: find.byType(PasswordField), matching: find.byType(TextField)),
          );

      expect(inner().obscureText, isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(inner().obscureText, isFalse);
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(inner().obscureText, isTrue);
    });
  });
}
