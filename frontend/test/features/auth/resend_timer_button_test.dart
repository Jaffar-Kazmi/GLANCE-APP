import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/auth/presentation/widgets/resend_timer_button.dart';

Future<void> _pump(WidgetTester tester, Future<bool> Function() onResend, {int seconds = 60}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: ResendTimerButton(onResend: onResend, seconds: seconds))),
    ),
  );
}

/// Removes the widget so its periodic timer is cancelled.
Future<void> _dispose(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  testWidgets('starts with a 1:00 countdown and the button is disabled', (tester) async {
    var calls = 0;
    await _pump(tester, () async {
      calls++;
      return true;
    });

    expect(find.text('Didn\'t receive the code?'), findsOneWidget);
    expect(find.text('Resend in 1:00'), findsOneWidget);
    expect(tester.widget<TextButton>(find.byType(TextButton)).onPressed, isNull);

    await tester.tap(find.byType(TextButton), warnIfMissed: false);
    await tester.pump();
    expect(calls, 0);
    await _dispose(tester);
  });

  testWidgets('counts down every second', (tester) async {
    await _pump(tester, () async => true);

    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Resend in 0:30'), findsOneWidget);

    await tester.pump(const Duration(seconds: 21));
    expect(find.text('Resend in 0:09'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('after 60 seconds the button says Resend and can be tapped', (tester) async {
    await _pump(tester, () async => true);

    await tester.pump(const Duration(seconds: 60));

    expect(find.text('Resend'), findsOneWidget);
    expect(tester.widget<TextButton>(find.byType(TextButton)).onPressed, isNotNull);
    await _dispose(tester);
  });

  testWidgets('tapping Resend calls onResend and restarts the countdown', (tester) async {
    var calls = 0;
    await _pump(tester, () async {
      calls++;
      return true;
    });
    await tester.pump(const Duration(seconds: 60));

    await tester.tap(find.text('Resend'));
    await tester.pump();
    await tester.pump();

    expect(calls, 1);
    expect(find.text('Resend in 1:00'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('if sending fails the button stays ready', (tester) async {
    var calls = 0;
    await _pump(tester, () async {
      calls++;
      return false;
    });
    await tester.pump(const Duration(seconds: 60));

    await tester.tap(find.text('Resend'));
    await tester.pump();
    await tester.pump();

    expect(calls, 1);
    expect(find.text('Resend'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('countdown length can be changed', (tester) async {
    await _pump(tester, () async => true, seconds: 5);
    expect(find.text('Resend in 0:05'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Resend'), findsOneWidget);
    await _dispose(tester);
  });
}
