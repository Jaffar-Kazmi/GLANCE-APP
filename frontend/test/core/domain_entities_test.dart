import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';

void main() {
  group('BodySurface (the 5 surfaces of FR-1.21)', () {
    test('there are exactly five surfaces', () {
      expect(BodySurface.values.length, 5);
    });

    test('labels', () {
      expect(BodySurface.values.map((b) => b.label).toList(), [
        'Oral Cavity',
        'Nails',
        'Eye (Conjunctiva)',
        'Tongue',
        'Palm',
      ]);
    });

    test('every surface has an instruction and a tip', () {
      for (final b in BodySurface.values) {
        expect(b.instruction, isNotEmpty, reason: b.label);
        expect(b.tip, isNotEmpty, reason: b.label);
      }
    });

    test('conjunctiva tip says to avoid flash', () {
      expect(BodySurface.conjunctiva.tip, contains('Avoid flash'));
    });
  });

  group('RiskUi (result screen texts)', () {
    test('labels', () {
      expect(RiskLevel.low.label, 'Low risk');
      expect(RiskLevel.moderate.label, 'Moderate risk');
      expect(RiskLevel.high.label, 'High risk');
    });

    test('recommendations match the requirement documents', () {
      expect(RiskLevel.low.recommendation, 'Standard routine monitoring recommended');
      expect(RiskLevel.moderate.recommendation,
          'Secondary clinical review and follow-up evaluation suggested');
      expect(RiskLevel.high.recommendation,
          'Immediate specialist referral and definitive diagnostic testing recommended');
    });

    test('each level has its own colour', () {
      expect(RiskLevel.low.color, AppColors.riskLow);
      expect(RiskLevel.moderate.color, AppColors.riskModerate);
      expect(RiskLevel.high.color, AppColors.riskHigh);
      expect({RiskLevel.low.color, RiskLevel.moderate.color, RiskLevel.high.color}.length, 3);
    });
  });

  group('FeedbackKind', () {
    test('labels', () {
      expect(FeedbackKind.feedback.label, 'Feedback');
      expect(FeedbackKind.bug.label, 'Bug report');
    });

    test('FeedbackReport keeps the screenshot path only when given', () {
      final withShot = FeedbackReport(kind: FeedbackKind.bug, message: 'App closes on export', screenshotPath: 'error.png');
      final without = FeedbackReport(kind: FeedbackKind.bug, message: 'App closes on export');
      expect(withShot.screenshotPath, 'error.png');
      expect(without.screenshotPath, isNull);
    });
  });
}
