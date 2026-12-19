import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/disclaimer_banner.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/test_helpers.dart';

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 300, scrollable: find.byType(Scrollable).first);
  await tester.pump();
}

void main() {
  late FakeResultApi api;

  setUp(() {
    resetDemoStore();
    HistoryStore.I.source = FakeHistoryApi([]);
    api = FakeResultApi();
  });

  group('Results page (decrypted AI result)', () {
    testWidgets('shows risk level, recommendation, patient line and disclaimer', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));

      expect(find.text('Results'), findsOneWidget);
      expect(find.text('Moderate risk'), findsOneWidget);
      expect(find.text(RiskLevel.moderate.recommendation), findsOneWidget);
      expect(find.text('Muhammad Bilal · SG63AF · 34y Male'), findsOneWidget);
      expect(find.text('PAT-20261121-001'), findsOneWidget);
      expect(find.text('Referral recommended'), findsOneWidget);
      expect(find.text('Uncertainty 28%'), findsOneWidget);
    });

    testWidgets('lists every condition with its risk score and confidence', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));

      expect(find.text('Condition risk scores'), findsOneWidget);
      expect(find.text('Anemia'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('Model confidence 86%'), findsOneWidget);
      expect(find.text('Palmar erythema'), findsOneWidget);
    });

    testWidgets('each risk level has its own title', (tester) async {
      for (final entry in {'Low': RiskLevel.low, 'High': RiskLevel.high}.entries) {
        await pumpPage(
          tester,
          ResultsPage(assessmentId: 'a1', initial: detail(risk: entry.key), api: api),
        );
        expect(find.text(entry.value.label), findsOneWidget);
      }
    });

    testWidgets('downloads the Grad-CAM heatmap through the API', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Eye (Conjunctiva)'));
      await settle(tester, 300);

      expect(find.text('Grad-CAM heatmaps'), findsOneWidget);
      expect(find.text('Eye (Conjunctiva)'), findsOneWidget);
      expect(find.text('Contribution to result: 100%'), findsOneWidget);
      expect(api.heatmapCalls, 1);
    });

    testWidgets('opened from History: loads the result from the server', (tester) async {
      api.detailResult = detail(risk: 'High');
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', readOnly: true, api: api));

      expect(api.detailCalls, 1);
      expect(find.text('High risk'), findsOneWidget);

      await _scrollTo(tester, find.widgetWithText(PrimaryButton, 'Back'));
      expect(find.widgetWithText(PrimaryButton, 'Back'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Done'), findsNothing);
    });

    testWidgets('a new result ends with a Done button', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.widgetWithText(PrimaryButton, 'Done'));

      expect(find.widgetWithText(PrimaryButton, 'Done'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Back'), findsNothing);
      expect(find.byType(DisclaimerBanner), findsOneWidget);
    });

    testWidgets('shows the server error with a Retry button', (tester) async {
      api.detailError = ApiException('Assessment not found.', statusCode: 404);
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', readOnly: true, api: api));

      expect(find.text('Assessment not found.'), findsOneWidget);

      api.detailError = null;
      api.detailResult = detail();
      await tester.tap(find.text('Retry'));
      await settle(tester, 300);

      expect(find.text('Moderate risk'), findsOneWidget);
    });
  });

  group('Clinician verdict (FR-1.36)', () {
    testWidgets('Confirm sends the verdict to the API', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      await tapButton(tester, find.text('Confirm'));
      await tester.enterText(find.byType(TextField), 'Pallor findings align with clinical examination.');
      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Submit verdict'));
      await settle(tester, 300);

      expect(api.verdicts, [
        {'status': 'Confirm', 'comment': 'Pallor findings align with clinical examination.'},
      ]);
      expect(find.text('Saved: Confirmed. You can change it below.'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Update verdict'), findsOneWidget);
    });

    testWidgets('Reject without a comment is blocked on the phone', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      await tapButton(tester, find.text('Reject'));
      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Submit verdict'));
      await settle(tester, 300);

      expect(find.textContaining('at least 10 characters'), findsOneWidget);
      expect(api.verdicts, isEmpty);
    });

    testWidgets('Reject with a short comment (under 10 characters) is blocked', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      await tapButton(tester, find.text('Reject'));
      await tester.enterText(find.byType(TextField), 'too short');
      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Submit verdict'));
      await settle(tester, 300);

      expect(find.textContaining('at least 10 characters'), findsOneWidget);
      expect(api.verdicts, isEmpty);
    });

    testWidgets('Reject with a real comment is sent', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      await tapButton(tester, find.text('Reject'));
      await tester.enterText(find.byType(TextField), 'Lighting glare caused false positive on conjunctiva.');
      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Submit verdict'));
      await settle(tester, 300);

      expect(api.verdicts.single['status'], 'Reject');
      expect(find.text('Saved: Rejected. You can change it below.'), findsOneWidget);
    });

    testWidgets('nothing chosen: asks to choose Confirm or Reject', (tester) async {
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Submit verdict'));
      await settle(tester, 300);

      expect(find.text('Please choose Confirm or Reject.'), findsOneWidget);
      expect(api.verdicts, isEmpty);
    });

    testWidgets('a verdict that is already saved is shown and can be updated', (tester) async {
      final d = detail(verdict: {
        'verdict_id': 'v0',
        'verdict_status': 'Reject',
        'comment': 'Glare on the conjunctiva photo.',
        'decided_at': '2026-11-21T06:15:30Z',
      });
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: d, api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      expect(find.text('Saved: Rejected. You can change it below.'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Update verdict'), findsOneWidget);
      expect(find.text('Glare on the conjunctiva photo.'), findsOneWidget);
    });

    testWidgets('a server error is shown under the form', (tester) async {
      api.verdictError = ApiException('AI analysis must complete before submitting a verdict.', statusCode: 400);
      await pumpPage(tester, ResultsPage(assessmentId: 'a1', initial: detail(), api: api));
      await _scrollTo(tester, find.text('Clinician verdict'));

      await tapButton(tester, find.text('Confirm'));
      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Submit verdict'));
      await settle(tester, 300);

      expect(find.text('AI analysis must complete before submitting a verdict.'), findsOneWidget);
    });
  });
}
