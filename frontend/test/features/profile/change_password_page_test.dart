import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/profile/presentation/pages/change_password_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/test_helpers.dart';

Finder get _current => find.byType(TextFormField).at(0);
Finder get _new => find.byType(TextFormField).at(1);
Finder get _confirm => find.byType(TextFormField).at(2);
Finder get _update => find.widgetWithText(PrimaryButton, 'Update password');

const _weakMessage =
    'Use 8+ characters with upper and lower case letters, a number and a symbol (e.g. @ # !)';

Future<void> _fill(WidgetTester tester, {String current = 'Glance@2026', String next = 'Glance@2027', String? confirm}) async {
  await tester.enterText(_current, current);
  await tester.enterText(_new, next);
  await tester.enterText(_confirm, confirm ?? next);
  await tester.pump();
}

void main() {
  setUp(resetDemoStore); // stored password = Glance@2026

  testWidgets('valid new password changes the password and closes the page', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await _fill(tester);
    await tapButton(tester, _update);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 600));

    expect(DemoStore.I.password, 'Glance@2027');
    expect(find.byType(ChangePasswordPage), findsNothing);
    expect(find.text('Password changed successfully'), findsOneWidget);
  });

  testWidgets('empty current password asks for it', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await _fill(tester, current: '');
    await tapButton(tester, _update);

    expect(find.text('Enter your password'), findsOneWidget);
    expect(DemoStore.I.password, 'Glance@2026');
  });

  testWidgets('wrong current password is rejected', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await _fill(tester, current: 'Wrong@123');
    await tapButton(tester, _update);

    expect(find.text('Current password is incorrect'), findsOneWidget);
    expect(DemoStore.I.password, 'Glance@2026');
  });

  testWidgets('weak new password is rejected', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await _fill(tester, next: 'pass123');
    await tapButton(tester, _update);

    expect(find.text(_weakMessage), findsOneWidget);
    expect(DemoStore.I.password, 'Glance@2026');
  });

  testWidgets('new password equal to the old one is rejected', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await _fill(tester, next: 'Glance@2026');
    await tapButton(tester, _update);

    expect(find.text('New password must be different from your current password'), findsOneWidget);
    expect(DemoStore.I.password, 'Glance@2026');
  });

  testWidgets('confirm password that does not match is rejected', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await _fill(tester, confirm: 'Glance@9999');
    await tapButton(tester, _update);

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(DemoStore.I.password, 'Glance@2026');
  });

  testWidgets('empty confirm password asks to re-enter', (tester) async {
    await pumpPushed(tester, const ChangePasswordPage());

    await tester.enterText(_current, 'Glance@2026');
    await tester.enterText(_new, 'Glance@2027');
    await tapButton(tester, _update);

    expect(find.text('Re-enter your password'), findsOneWidget);
  });
}
