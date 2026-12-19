// Table 3.24 (View AI Assessment Results): FR-1.32, FR-1.35, FR-1.38.
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';

void main() {
  test('FR-1.38: exact recommendation per risk level', () {
    expect(RiskLevel.low.recommendation, 'Standard routine monitoring recommended');
    expect(RiskLevel.moderate.recommendation, 'Secondary clinical review and follow-up evaluation suggested');
    expect(RiskLevel.high.recommendation, 'Immediate specialist referral and definitive diagnostic testing recommended');
  });

  test('FR-1.35: the three risk categories are parsed (case-insensitive), unknown = null', () {
    expect(riskLevelFromApi('Low'), RiskLevel.low);
    expect(riskLevelFromApi(' MODERATE '), RiskLevel.moderate);
    expect(riskLevelFromApi('high'), RiskLevel.high);
    expect(riskLevelFromApi('critical'), isNull);
    expect(riskLevelFromApi(null), isNull);
  });

  test('FR-1.32: prediction labels and 0..1 scores parse safely', () {
    final p = ConditionPredictionModel.fromJson({'condition_code': 'PALMAR_ERYTHEMA', 'risk_score': 0.5, 'confidence': 1});
    expect(p.label, 'Palmar erythema');
    expect(p.confidence, 1.0);
    final empty = ConditionPredictionModel.fromJson({});
    expect(empty.riskScore, 0);
  });

  test('detail without ai_result is not completed-with-result', () {
    final d = AssessmentDetailModel.fromJson({'assessment_id': 'x', 'status': 'analyzing'});
    expect(d.aiResult, isNull);
    expect(d.isAnalyzing, isTrue);
  });
}
