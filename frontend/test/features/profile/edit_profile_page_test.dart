import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/test_helpers.dart';

Finder get _name => find.byType(TextFormField).at(0);
Finder get _email => find.byType(TextFormField).at(1);
Finder get _phone => find.byType(TextFormField).at(2);
Finder get _save => find.widgetWithText(PrimaryButton, 'Save changes');

Future<void> _saveAndWait(WidgetTester tester) async {
  await tapButton(tester, _save);
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUp(resetDemoStore);

  testWidgets('fields show the current profile', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    expect(find.text('Dr Ayesha Khan'), findsOneWidget);
    expect(find.text('clinician01@gmail.com'), findsOneWidget);
  });

  testWidgets('email is read-only and the page says why', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    final emailInput = tester.widget<TextField>(
      find.descendant(of: _email, matching: find.byType(TextField)),
    );
    expect(emailInput.enabled, isFalse);
    expect(find.text('Email is your login and cannot be changed here.'), findsOneWidget);
  });

  testWidgets('valid name and phone are saved', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    await tester.enterText(_name, 'Dr Sara Ahmed');
    await tester.enterText(_phone, '03001234567');
    await _saveAndWait(tester);

    expect(DemoStore.I.userName, 'Dr Sara Ahmed');
    expect(DemoStore.I.phone, '03001234567');
    expect(find.text('Profile updated'), findsOneWidget);
    expect(find.byType(EditProfilePage), findsNothing);
  });

  testWidgets('phone can be left empty', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    await tester.enterText(_phone, '');
    await _saveAndWait(tester);

    expect(DemoStore.I.phone, isEmpty);
    expect(find.text('Profile updated'), findsOneWidget);
  });

  testWidgets('one character name is rejected and nothing is saved', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    await tester.enterText(_name, 'A');
    await tapButton(tester, _save);

    expect(find.text('Your name looks too short'), findsOneWidget);
    expect(DemoStore.I.userName, 'Dr Ayesha Khan');
  });

  testWidgets('empty name is rejected', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    await tester.enterText(_name, '');
    await tapButton(tester, _save);

    expect(find.text('Enter your full name'), findsOneWidget);
    expect(DemoStore.I.userName, 'Dr Ayesha Khan');
  });

  testWidgets('letters in the phone field are rejected', (tester) async {
    await pumpPushed(tester, const EditProfilePage());

    await tester.enterText(_phone, 'abcd');
    await tapButton(tester, _save);

    expect(find.text('Enter a valid phone number'), findsOneWidget);
    expect(DemoStore.I.phone, isEmpty);
  });
}
