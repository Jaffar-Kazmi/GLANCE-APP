import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/theme/app_theme.dart';

/// Phone sized screen (about 411 x 891 logical pixels) so the pages do not overflow.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Shows [page] directly as the home of a MaterialApp.
Future<void> pumpPage(WidgetTester tester, Widget page) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page));
  await settle(tester);
}

/// Opens [page] by pushing it on top of a small host page. Use this for pages
/// that call Navigator.pop() when they finish.
Future<void> pumpPushed(WidgetTester tester, Widget page) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => page),
              ),
              child: const Text('open host'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open host'));
  await settle(tester);
}

/// Lets animations and short timers finish without using pumpAndSettle, which
/// would wait forever on animations that repeat.
Future<void> settle(WidgetTester tester, [int milliseconds = 2000]) async {
  await tester.pump();
  await tester.pump(Duration(milliseconds: milliseconds));
}

/// Ticks the little rounded AppCheckbox (taps its box, not the label link).
Future<void> tapCheckbox(WidgetTester tester, Finder checkbox) async {
  await tester.ensureVisible(checkbox);
  await tester.pump();
  await tester.tapAt(tester.getTopLeft(checkbox) + const Offset(12, 16));
  await tester.pump();
}

Future<void> tapButton(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await tester.pump();
}

/// Puts the in-memory store back to a known state before every test.
void resetDemoStore() {
  final s = DemoStore.I;
  s.reset();
  s.userName = 'Dr Ayesha Khan';
  s.userEmail = 'clinician01@gmail.com';
  s.phone = '';
  s.designation = 'Clinician';
  s.institution = '';
  s.password = 'Glance@2026';
  s.biometricEnabled = false;
  s.deletionRequestedAt = null;
  s.feedbackReports.clear();
}
