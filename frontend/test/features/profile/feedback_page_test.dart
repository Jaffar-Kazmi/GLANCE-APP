import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';
import 'package:glance_app/features/profile/presentation/pages/feedback_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/test_helpers.dart';

Finder get _message => find.byType(TextFormField).first;
Finder get _submit => find.widgetWithText(PrimaryButton, 'Submit');

void main() {
  setUp(resetDemoStore);

  testWidgets('opens on Feedback without a screenshot picker', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    expect(find.text('Your feedback'), findsOneWidget);
    expect(find.text('Attach a screenshot (optional)'), findsNothing);
  });

  testWidgets('empty message is rejected', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    await tapButton(tester, _submit);

    expect(find.text('Please write your feedback'), findsOneWidget);
    expect(DemoStore.I.feedbackReports, isEmpty);
  });

  testWidgets('9 characters are rejected', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    await tester.enterText(_message, 'too short');
    await tapButton(tester, _submit);

    expect(find.text('Please write at least 10 characters'), findsOneWidget);
    expect(DemoStore.I.feedbackReports, isEmpty);
  });

  testWidgets('10 characters are accepted and the thank you dialog is shown', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    await tester.enterText(_message, 'exactly 10');
    await tapButton(tester, _submit);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Thank you, your feedback has been submitted'), findsOneWidget);
    expect(DemoStore.I.feedbackReports.length, 1);
    expect(DemoStore.I.feedbackReports.first.kind, FeedbackKind.feedback);
    expect(DemoStore.I.feedbackReports.first.message, 'exactly 10');
    expect(DemoStore.I.feedbackReports.first.screenshotPath, isNull);
  });

  testWidgets('OK on the dialog closes the page', (tester) async {
    await pumpPushed(tester, const FeedbackPage());
    await tester.enterText(_message, 'Camera guide is helpful');
    await tapButton(tester, _submit);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('OK'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(FeedbackPage), findsNothing);
  });

  testWidgets('Bug report shows the screenshot picker and a different label', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    await tester.tap(find.text('Bug report'));
    await tester.pump();

    expect(find.text('What went wrong?'), findsOneWidget);
    expect(find.text('Attach a screenshot (optional)'), findsOneWidget);
  });

  testWidgets('switching back to Feedback hides the screenshot picker again', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    await tester.tap(find.text('Bug report'));
    await tester.pump();
    await tester.tap(find.text('Feedback'));
    await tester.pump();

    expect(find.text('Your feedback'), findsOneWidget);
    expect(find.text('Attach a screenshot (optional)'), findsNothing);
  });

  testWidgets('bug report without a screenshot is sent', (tester) async {
    await pumpPushed(tester, const FeedbackPage());

    await tester.tap(find.text('Bug report'));
    await tester.pump();
    await tester.enterText(_message, 'App closes on export');
    await tapButton(tester, _submit);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Thank you, your feedback has been submitted'), findsOneWidget);
    final report = DemoStore.I.feedbackReports.single;
    expect(report.kind, FeedbackKind.bug);
    expect(report.message, 'App closes on export');
    expect(report.screenshotPath, isNull);
  });
}
