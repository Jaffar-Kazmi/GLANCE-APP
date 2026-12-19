import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/profile/presentation/pages/delete_account_page.dart';
import 'package:glance_app/shared/widgets/app_checkbox.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/test_helpers.dart';

Finder get _password => find.byType(TextFormField).first;
Finder get _request => find.widgetWithText(PrimaryButton, 'Request deletion');

void main() {
  setUp(resetDemoStore); // stored password = Glance@2026

  testWidgets('page explains the 30 day grace period', (tester) async {
    await pumpPushed(tester, const DeleteAccountPage());

    expect(find.text('Your account is deactivated for 30 days.'), findsOneWidget);
    expect(find.text('If you log in during these 30 days, deletion is cancelled and nothing is lost.'),
        findsOneWidget);
  });

  testWidgets('empty password asks for the password', (tester) async {
    await pumpPushed(tester, const DeleteAccountPage());
    await tapCheckbox(tester, find.byType(AppCheckbox));

    await tapButton(tester, _request);

    expect(find.text('Enter your password'), findsOneWidget);
    expect(find.text('Request account deletion?'), findsNothing);
    expect(DemoStore.I.deletionRequestedAt, isNull);
  });

  testWidgets('wrong password is rejected', (tester) async {
    await pumpPushed(tester, const DeleteAccountPage());
    await tester.enterText(_password, 'Wrong@123');
    await tapCheckbox(tester, find.byType(AppCheckbox));

    await tapButton(tester, _request);

    expect(find.text('Incorrect password'), findsOneWidget);
    expect(find.text('Request account deletion?'), findsNothing);
    expect(DemoStore.I.deletionRequestedAt, isNull);
  });

  testWidgets('correct password but "I understand" not ticked: no dialog', (tester) async {
    await pumpPushed(tester, const DeleteAccountPage());
    await tester.enterText(_password, 'Glance@2026');

    await tapButton(tester, _request);

    expect(find.text('Please confirm to continue'), findsOneWidget);
    expect(find.text('Request account deletion?'), findsNothing);
    expect(DemoStore.I.deletionRequestedAt, isNull);
  });

  testWidgets('valid request opens the confirmation dialog', (tester) async {
    await pumpPushed(tester, const DeleteAccountPage());
    await tester.enterText(_password, 'Glance@2026');
    await tapCheckbox(tester, find.byType(AppCheckbox));

    await tapButton(tester, _request);
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Request account deletion?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Deactivate'), findsOneWidget);
  });

  testWidgets('Cancel in the dialog keeps the account active', (tester) async {
    await pumpPushed(tester, const DeleteAccountPage());
    await tester.enterText(_password, 'Glance@2026');
    await tapCheckbox(tester, find.byType(AppCheckbox));
    await tapButton(tester, _request);
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Request account deletion?'), findsNothing);
    expect(find.byType(DeleteAccountPage), findsOneWidget);
    expect(DemoStore.I.deletionRequestedAt, isNull);
  });

  // The "Deactivate" button goes on to open the real login page, which needs
  // the network layer. Its effect on the data (30 day date, cancel on login)
  // is covered in core/demo_store_test.dart.
}
