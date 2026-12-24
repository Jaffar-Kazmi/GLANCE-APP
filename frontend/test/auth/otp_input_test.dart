import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/auth/presentation/widgets/otp_input.dart';

void main() {
  testWidgets('tapping the code boxes reopens the keyboard after it was closed', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OtpCubeInput(controller: OtpCubeController(), onCompleted: (_) {}),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    // Closing the keyboard (back button, or a visit to the mail app) keeps the focus.
    tester.testTextInput.hide();
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.tapAt(tester.getCenter(find.byType(AnimatedOpacity).at(2)));
    await tester.pump();
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    tester.testTextInput.enterText('123');
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
