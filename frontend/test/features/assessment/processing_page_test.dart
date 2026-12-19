import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_theme.dart';
import 'package:glance_app/features/assessment/presentation/pages/processing_page.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/test_helpers.dart';

ScreeningSession _session({String? assessmentId = 'c56a4180-65aa-42ec-a945-5fd21dec0538'}) => ScreeningSession(
      id: 'SG63AF',
      name: 'Muhammad Bilal',
      age: 34,
      sex: 'Male',
      assessmentId: assessmentId,
    );

Future<void> _open(WidgetTester tester, ScreeningSession s, FakeResultApi api) async {
  usePhoneScreen(tester);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: ProcessingPage(session: s, api: api)));
}

/// Runs the fake clock forward (polling uses real Future.delayed timers).
Future<void> _wait(WidgetTester tester, {int seconds = 6}) async {
  for (var i = 0; i < seconds * 2; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  setUp(() {
    resetDemoStore();
    HistoryStore.I.source = FakeHistoryApi([summary()]);
  });

  testWidgets('starts the analysis, polls until completed, then shows the result', (tester) async {
    final api = FakeResultApi(statuses: ['analyzing', 'completed'], detailResult: detail());
    final s = _session();
    DemoStore.I.saveDraft(s);

    await _open(tester, s, api);
    await tester.pump();
    expect(find.text('Analysing...'), findsOneWidget);

    await _wait(tester);

    expect(api.analyzeCalls, 1);
    expect(api.detailCalls, 2); // one "analyzing", one "completed"
    expect(find.byType(ResultsPage), findsOneWidget);
    expect(find.text('Moderate risk'), findsOneWidget);
    expect(DemoStore.I.drafts, isEmpty, reason: 'the draft is finished');
  });

  testWidgets('a failed analysis shows an error and Try again runs it once more', (tester) async {
    final api = FakeResultApi(statuses: ['failed']);
    await _open(tester, _session(), api);
    await _wait(tester, seconds: 3);

    expect(find.text('Analysis failed'), findsOneWidget);
    expect(find.byType(ResultsPage), findsNothing);

    await tester.tap(find.widgetWithText(PrimaryButton, 'Try again'));
    await _wait(tester, seconds: 3);

    expect(api.analyzeCalls, 2);
  });

  testWidgets('the server refuses to start (no photos): its message is shown', (tester) async {
    final api = FakeResultApi(
      analyzeError: ApiException('Capture at least one surface image before running AI analysis.', statusCode: 400),
    );
    await _open(tester, _session(), api);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Capture at least one surface image before running AI analysis.'), findsOneWidget);
    expect(api.detailCalls, 0, reason: 'no polling when the analysis did not start');
  });

  testWidgets('a session without a server id cannot be analysed', (tester) async {
    final api = FakeResultApi();
    await _open(tester, _session(assessmentId: null), api);
    await tester.pump();

    expect(find.textContaining('not linked to the server'), findsOneWidget);
    expect(api.analyzeCalls, 0);
  });
}
