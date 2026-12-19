import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/history/presentation/pages/history_page.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/disclaimer_banner.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

import '../../helpers/test_helpers.dart';

ScreeningSession _done(String id, String name, RiskLevel level) {
  final s = ScreeningSession(id: id, name: name, age: 35, sex: 'Male');
  s.overall = level;
  return s;
}
-
void main() {
  setUp(resetDemoStore);

  group('History page', () {
    testWidgets('shows an empty message when there are no screenings', (tester) async {
      await pumpPage(tester, const HistoryPage());

      expect(find.text('History'), findsOneWidget);
      expect(find.text('No screenings yet'), findsOneWidget);
    });

    testWidgets('lists completed screenings with patient code and risk badge', (tester) async {
      DemoStore.I.history.add(_done('A7K9P2', 'Ali Raza', RiskLevel.high));
      DemoStore.I.history.add(_done('B3M4Q8', 'Sara Ahmed', RiskLevel.low));
      await pumpPage(tester, const HistoryPage());

      expect(find.text('Ali Raza · A7K9P2'), findsOneWidget);
      expect(find.text('Sara Ahmed · B3M4Q8'), findsOneWidget);
      expect(find.text('High risk'), findsOneWidget);
      expect(find.text('Low risk'), findsOneWidget);
      expect(find.text('No screenings yet'), findsNothing);
    });

    testWidgets('keeps the order of the store (newest first)', (tester) async {
      DemoStore.I.history.add(_done('NEW111', 'Newest Patient', RiskLevel.low));
      DemoStore.I.history.add(_done('OLD222', 'Oldest Patient', RiskLevel.low));
      await pumpPage(tester, const HistoryPage());

      final newestY = tester.getTopLeft(find.text('Newest Patient · NEW111')).dy;
      final oldestY = tester.getTopLeft(find.text('Oldest Patient · OLD222')).dy;
      expect(newestY, lessThan(oldestY));
    });

    testWidgets('opening a record shows its result in read-only mode', (tester) async {
      DemoStore.I.history.add(_done('A7K9P2', 'Ali Raza', RiskLevel.high));
      await pumpPage(tester, const HistoryPage());

      await tester.tap(find.text('Ali Raza · A7K9P2'));
      await settle(tester, 600);

      expect(find.byType(ResultsPage), findsOneWidget);
      expect(find.text(RiskLevel.high.recommendation), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Back'), findsOneWidget);
    });

    testWidgets('Back returns to the history list', (tester) async {
      DemoStore.I.history.add(_done('A7K9P2', 'Ali Raza', RiskLevel.high));
      await pumpPage(tester, const HistoryPage());
      await tester.tap(find.text('Ali Raza · A7K9P2'));
      await settle(tester, 600);

      await tapButton(tester, find.widgetWithText(PrimaryButton, 'Back'));
      await settle(tester, 600);

      expect(find.byType(ResultsPage), findsNothing);
      expect(find.text('Ali Raza · A7K9P2'), findsOneWidget);
    });
  });

  group('Results page', () {
    for (final level in RiskLevel.values) {
      testWidgets('${level.label}: shows label, recommendation and disclaimer', (tester) async {
        await pumpPage(tester, ResultsPage(session: _done('A7K9P2', 'Ali Raza', level)));

        expect(find.text('Results'), findsOneWidget);
        expect(find.text(level.label), findsOneWidget);
        expect(find.text(level.recommendation), findsOneWidget);
        expect(find.byType(DisclaimerBanner), findsOneWidget);
      });
    }

    testWidgets('shows patient name, code, age and sex', (tester) async {
      await pumpPage(tester, ResultsPage(session: _done('A7K9P2', 'Ali Raza', RiskLevel.low)));

      expect(find.text('Ali Raza · A7K9P2 · 35y Male'), findsOneWidget);
    });

    testWidgets('has a per-surface confidence section', (tester) async {
      await pumpPage(tester, ResultsPage(session: _done('A7K9P2', 'Ali Raza', RiskLevel.low)));

      expect(find.text('Per-surface confidence'), findsOneWidget);
    });

    testWidgets('falls back to Low risk when no overall result is set', (tester) async {
      final s = ScreeningSession(id: 'A7K9P2', name: 'Ali Raza', age: 35, sex: 'Male');
      await pumpPage(tester, ResultsPage(session: s));

      expect(find.text('Low risk'), findsOneWidget);
    });

    testWidgets('new result ends with a Done button', (tester) async {
      await pumpPage(tester, ResultsPage(session: _done('A7K9P2', 'Ali Raza', RiskLevel.low)));

      expect(find.widgetWithText(PrimaryButton, 'Done'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Back'), findsNothing);
    });

    testWidgets('read-only result ends with a Back button', (tester) async {
      await pumpPage(
        tester,
        ResultsPage(session: _done('A7K9P2', 'Ali Raza', RiskLevel.low), readOnly: true),
      );

      expect(find.widgetWithText(PrimaryButton, 'Back'), findsOneWidget);
      expect(find.widgetWithText(PrimaryButton, 'Done'), findsNothing);
    });
  });
}
