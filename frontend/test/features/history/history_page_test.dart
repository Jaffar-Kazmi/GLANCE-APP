import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/presentation/pages/history_page.dart';

import '../../helpers/fake_api.dart';
import '../../helpers/test_helpers.dart';

void main() {
  late FakeHistoryApi api;

  void useRows(List<AssessmentSummaryModel> rows) {
    api = FakeHistoryApi([...rows]);
    HistoryStore.I.source = api;
  }

  setUp(resetDemoStore);

  group('History page (GET /v1/assessments)', () {
    testWidgets('shows an empty message when there are no screenings', (tester) async {
      useRows([]);
      await pumpPage(tester, const HistoryPage());

      expect(find.text('History'), findsOneWidget);
      expect(find.text('No screenings yet'), findsOneWidget);
    });

    testWidgets('lists screenings with patient code, session code and risk badge', (tester) async {
      useRows([
        summary(code: 'A7K9P2', name: 'Ali Raza', session: 'PAT-20261121-002', risk: 'High'),
        summary(code: 'B3M4Q8', name: 'Sara Ahmed', session: 'PAT-20261121-001', risk: 'Low'),
      ]);
      await pumpPage(tester, const HistoryPage());

      expect(find.text('Ali Raza · A7K9P2'), findsOneWidget);
      expect(find.text('Sara Ahmed · B3M4Q8'), findsOneWidget);
      expect(find.textContaining('PAT-20261121-002'), findsOneWidget);
      expect(find.text('High risk'), findsOneWidget);
      expect(find.text('Low risk'), findsOneWidget);
    });

    testWidgets('keeps the order the server sends (newest first)', (tester) async {
      useRows([
        summary(code: 'NEW111', name: 'Newest Patient', session: 'PAT-20261121-002'),
        summary(code: 'OLD222', name: 'Oldest Patient', session: 'PAT-20261121-001'),
      ]);
      await pumpPage(tester, const HistoryPage());

      final newestY = tester.getTopLeft(find.text('Newest Patient · NEW111')).dy;
      final oldestY = tester.getTopLeft(find.text('Oldest Patient · OLD222')).dy;
      expect(newestY, lessThan(oldestY));
    });

    testWidgets('drafts and failed runs are not part of the history', (tester) async {
      useRows([
        summary(code: 'A7K9P2', name: 'Ali Raza', session: 'PAT-20261121-002', risk: null, status: 'draft'),
        summary(code: 'B3M4Q8', name: 'Sara Ahmed', session: 'PAT-20261121-001'),
      ]);
      await pumpPage(tester, const HistoryPage());

      expect(find.text('Ali Raza · A7K9P2'), findsNothing);
      expect(find.text('Sara Ahmed · B3M4Q8'), findsOneWidget);
    });

    testWidgets('shows the clinician verdict next to the session code', (tester) async {
      useRows([summary(verdict: 'Confirm')]);
      await pumpPage(tester, const HistoryPage());

      expect(find.textContaining('Confirmed'), findsOneWidget);
    });

    testWidgets('search sends ?search= to the server and shows only the matches', (tester) async {
      useRows([
        summary(code: 'A7K9P2', name: 'Ali Raza', session: 'PAT-20261121-002'),
        summary(code: 'B3M4Q8', name: 'Sara Ahmed', session: 'PAT-20261121-001'),
      ]);
      await pumpPage(tester, const HistoryPage());

      await tester.enterText(find.byType(TextField), 'sara');
      await settle(tester, 700); // 400 ms debounce

      expect(api.searches, contains('sara'));
      expect(find.text('Sara Ahmed · B3M4Q8'), findsOneWidget);
      expect(find.text('Ali Raza · A7K9P2'), findsNothing);
    });

    testWidgets('search by 6-character patient code works', (tester) async {
      useRows([
        summary(code: 'A7K9P2', name: 'Ali Raza', session: 'PAT-20261121-002'),
        summary(code: 'B3M4Q8', name: 'Sara Ahmed', session: 'PAT-20261121-001'),
      ]);
      await pumpPage(tester, const HistoryPage());

      await tester.enterText(find.byType(TextField), 'A7K9P2');
      await settle(tester, 700);

      expect(find.text('Ali Raza · A7K9P2'), findsOneWidget);
      expect(find.text('Sara Ahmed · B3M4Q8'), findsNothing);
    });

    testWidgets('a search without matches says so', (tester) async {
      useRows([summary()]);
      await pumpPage(tester, const HistoryPage());

      await tester.enterText(find.byType(TextField), 'zzz');
      await settle(tester, 700);

      expect(find.text('No matching screenings'), findsOneWidget);
    });

    testWidgets('clearing the search brings the full list back', (tester) async {
      useRows([
        summary(code: 'A7K9P2', name: 'Ali Raza', session: 'PAT-20261121-002'),
        summary(code: 'B3M4Q8', name: 'Sara Ahmed', session: 'PAT-20261121-001'),
      ]);
      await pumpPage(tester, const HistoryPage());
      await tester.enterText(find.byType(TextField), 'sara');
      await settle(tester, 700);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await settle(tester, 300);

      expect(find.text('Ali Raza · A7K9P2'), findsOneWidget);
      expect(find.text('Sara Ahmed · B3M4Q8'), findsOneWidget);
    });

    testWidgets('long-press asks first, then hides the screening on the server', (tester) async {
      useRows([summary(code: 'A7K9P2', name: 'Ali Raza', session: 'PAT-20261121-002')]);
      await pumpPage(tester, const HistoryPage());

      await tester.longPress(find.text('Ali Raza · A7K9P2'));
      await settle(tester, 300);
      expect(find.text('Hide this screening?'), findsOneWidget);

      await tester.tap(find.text('Hide'));
      await settle(tester, 600);

      expect(api.hidden, ['id-PAT-20261121-002']);
      expect(find.text('Ali Raza · A7K9P2'), findsNothing);
    });
  });
}
