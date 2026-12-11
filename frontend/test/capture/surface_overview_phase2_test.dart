// Task 4 (Phase 2 UI) + FR-1.29 (Analyze needs >= 1 photo).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/pages/surface_overview_page.dart';
import 'package:glance_app/features/capture/presentation/widgets/coming_soon_surface.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

Widget _app(Widget child) => MaterialApp(home: child);

void main() {
  testWidgets('3 active cards and ONE "More surfaces coming soon" card', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final s = ScreeningSession(id: 'A7K9P2', name: 'Ali', age: 40, sex: 'Male');
    await tester.pumpWidget(_app(SurfaceOverviewPage(session: s)));

    expect(find.text('Capture 3 surfaces'), findsOneWidget);
    expect(find.text('0 / 3'), findsOneWidget);
    for (final b in BodySurface.active) {
      expect(find.byKey(ValueKey('surface-card-${b.name}')), findsOneWidget);
    }
    expect(find.text(MoreSurfacesComingSoon.title), findsOneWidget);
    expect(find.text('Surface 1 — Coming Soon'), findsNothing);
    expect(find.text('Surface 2 — Coming Soon'), findsNothing);
    expect(find.bySemanticsLabel('Tongue'), findsNothing);
    expect(find.bySemanticsLabel('Palm'), findsNothing);
  });

  testWidgets('per-surface screening shows only its one surface', (tester) async {
    for (final b in BodySurface.active) {
      final s = ScreeningSession(id: 'A7K9P2', name: 'Ali', age: 40, sex: 'Male', surface: b);
      await tester.pumpWidget(_app(SurfaceOverviewPage(session: s, autoOpenCamera: false)));
      expect(find.text('Capture ${b.label}'), findsOneWidget);
      expect(find.text('0 / 1'), findsOneWidget);
      expect(find.byKey(ValueKey('surface-card-${b.name}')), findsOneWidget);
      for (final other in BodySurface.values.where((x) => x != b)) {
        expect(find.byKey(ValueKey('surface-card-${other.name}')), findsNothing);
      }
      expect(find.text(MoreSurfacesComingSoon.title), findsNothing);
      expect(s.targetSurfaces, [b]);
      expect(s.missingSurfaces, [b]);
      s.images[b] = '/tmp/x.jpg';
      expect(s.isComplete, isTrue);
    }
  });

  testWidgets('FR-1.29: Analyze is disabled with 0 photos', (tester) async {
    final s = ScreeningSession(id: 'A7K9P2', name: 'Ali', age: 40, sex: 'Male');
    await tester.pumpWidget(_app(SurfaceOverviewPage(session: s)));
    final analyze = tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'Analyze'));
    expect(analyze.onPressed, isNull);
  });

  testWidgets('Coming Soon wrapper blocks every tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: Center(
        child: ComingSoonSurface(
          surface: BodySurface.palm,
          child: SizedBox(
            width: 200,
            height: 80,
            child: InkWell(key: const ValueKey('inner'), onTap: () => taps++),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('Surface 2 — Coming Soon'), warnIfMissed: false);
    await tester.tap(find.byKey(const ValueKey('inner')), warnIfMissed: false);
    expect(taps, 0);
  });
}
