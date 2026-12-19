import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/pages/capture_guide_page.dart';

Future<CaptureSource?> _openGuide(WidgetTester tester, {required bool startCapture, String? tap}) async {
  CaptureSource? result;
  var popped = false;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await Navigator.of(context).push<CaptureSource>(
            MaterialPageRoute(
              builder: (_) => CaptureGuidePage(initialSurface: BodySurface.nails, startCapture: startCapture),
            ),
          );
          popped = true;
        },
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  if (tap != null) {
    await tester.ensureVisible(find.text(tap));
    await tester.tap(find.text(tap));
    await tester.pumpAndSettle();
    expect(popped, isTrue);
  }
  return result;
}

void main() {
  testWidgets('guide before capture offers camera and gallery', (tester) async {
    await _openGuide(tester, startCapture: true);
    expect(find.text('Start capturing'), findsOneWidget);
    expect(find.text('Upload from gallery'), findsOneWidget);
  });

  testWidgets('"Upload from gallery" returns gallery', (tester) async {
    expect(await _openGuide(tester, startCapture: true, tap: 'Upload from gallery'), CaptureSource.gallery);
  });

  testWidgets('"Start capturing" returns camera', (tester) async {
    expect(await _openGuide(tester, startCapture: true, tap: 'Start capturing'), CaptureSource.camera);
  });

  testWidgets('read-only guide has no gallery button', (tester) async {
    await _openGuide(tester, startCapture: false);
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Upload from gallery'), findsNothing);
  });
}
