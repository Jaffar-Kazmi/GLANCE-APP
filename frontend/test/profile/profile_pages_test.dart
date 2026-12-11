// Profile screens talk to the server and react to its answers.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/auth/data/models/clinician_model.dart';
import 'package:glance_app/features/profile/data/datasources/remote/profile_remote_datasource.dart';
import 'package:glance_app/features/profile/presentation/pages/change_password_page.dart';
import 'package:glance_app/features/profile/presentation/pages/notification_settings_page.dart';

import '../helpers/fake_dio.dart';

ClinicianModel _me({bool hasPassword = true}) => ClinicianModel(
      clinicianId: 'c1',
      fullName: 'Dr A',
      email: 'a@x.com',
      emailVerified: true,
      pushEnabled: true,
      hasPassword: hasPassword,
    );

/// Dio's fake adapter answers through real futures: pump a few frames.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

/// Lets snackbars time out so no timer is left when the test ends.
Future<void> _finish(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await t.pumpWidget(const SizedBox());
}

Future<void> _pump(WidgetTester t, Widget page) async {
  await t.pumpWidget(MaterialApp(home: page));
  await t.pump();
}

void main() {
  testWidgets('notification toggle is undone when the server refuses', (t) async {
    DemoStore.I.applyServerProfile(_me());
    final dio = fakeDio((o) => (status: 500, body: {'detail': 'Server error'}));
    await _pump(t, NotificationSettingsPage(api: ProfileRemoteDataSource(dio: dio)));

    await t.tap(find.byType(Switch).first);
    await _settle(t);
    expect(DemoStore.I.notifications.assessmentComplete, isTrue);
    expect(find.text(FriendlyErrors.serverError), findsOneWidget);
    await _finish(t);
  });

  testWidgets('notification toggle is kept when the server saves it', (t) async {
    DemoStore.I.applyServerProfile(_me());
    final dio = fakeDio((o) => (status: 200, body: {
          'clinician_id': 'c1', 'full_name': 'Dr A', 'email': 'a@x.com', 'email_verified': true,
          'push_enabled': false, 'draft_reminders_enabled': true,
        }));
    await _pump(t, NotificationSettingsPage(api: ProfileRemoteDataSource(dio: dio)));
    await t.tap(find.byType(Switch).first);
    await _settle(t);
    expect(DemoStore.I.notifications.assessmentComplete, isFalse);
    await _finish(t);
  });

  testWidgets('change password: wrong current password shows the server message', (t) async {
    DemoStore.I.applyServerProfile(_me());
    final dio = fakeDio((o) => (status: 400, body: {'detail': 'Current password is incorrect.'}));
    await _pump(t, ChangePasswordPage(api: ProfileRemoteDataSource(dio: dio)));

    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'Wrong!Pass1');
    await t.enterText(fields.at(1), 'N3w!Password');
    await t.enterText(fields.at(2), 'N3w!Password');
    await t.tap(find.text('Update password'));
    await _settle(t);
    expect(find.text('Your current password is incorrect.'), findsWidgets);
    await _finish(t);
  });

  testWidgets('change password: new = current is refused before any call', (t) async {
    DemoStore.I.applyServerProfile(_me());
    final a = <FakeAdapter>[];
    final dio = fakeDio((o) => (status: 200, body: {}), capture: a);
    await _pump(t, ChangePasswordPage(api: ProfileRemoteDataSource(dio: dio)));
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'Same!Pass1');
    await t.enterText(fields.at(1), 'Same!Pass1');
    await t.enterText(fields.at(2), 'Same!Pass1');
    await t.tap(find.text('Update password'));
    await t.pump();
    expect(find.text('New password must be different from your current password'), findsOneWidget);
    expect(a.single.calls, isEmpty);
  });

  testWidgets('Google-only account sees a note instead of the form', (t) async {
    DemoStore.I.applyServerProfile(_me(hasPassword: false));
    await _pump(t, const ChangePasswordPage());
    expect(find.byKey(const Key('google-only-password-note')), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });
}
