import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/app.dart';

void main() {
  testWidgets('Onboarding splash shows', (WidgetTester tester) async {
    await tester.pumpWidget(const GlanceApp());
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Swipe up to enter'), findsOneWidget);
  });
}
