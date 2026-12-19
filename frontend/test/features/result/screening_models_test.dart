import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/data/models/verdict_model.dart';

import '../../helpers/fake_api.dart';

void main() {
  group('AssessmentDetailModel (GET /v1/assessments/{id})', () {
    test('parses the completed example of the Phase 3 guide', () {
      final d = AssessmentDetailModel.fromJson(detailJson());
      expect(d.isCompleted, isTrue);
      expect(d.sessionCode, 'PAT-20261121-001');
      expect(d.patientName, 'Muhammad Bilal');
      expect(d.patientCode, 'SG63AF');
      expect(d.patientAge, 34);
      expect(d.patientSex, 'Male');
      expect(d.verdict, isNull);

      final ai = d.aiResult!;
      expect(ai.modelVersion, 'glance-fusion-v0.1-mock');
      expect(ai.risk, RiskLevel.moderate);
      expect(ai.uncertainty, 0.28);
      expect(ai.needsReferral, isTrue);
      expect(ai.predictions.length, 2);
      expect(ai.predictions.first.riskScore, 0.72);
      expect(ai.predictions.first.confidence, 0.86);
      expect(ai.heatmaps.single.contribution, 1.0);
    });

    test('an analysing assessment has no result yet', () {
      final d = AssessmentDetailModel.fromJson(detailJson(status: 'analyzing'));
      expect(d.isAnalyzing, isTrue);
      expect(d.isCompleted, isFalse);
      expect(d.aiResult, isNull);
    });

    test('a failed assessment is recognised', () {
      expect(AssessmentDetailModel.fromJson(detailJson(status: 'failed')).isFailed, isTrue);
    });

    test('parses an existing verdict', () {
      final d = AssessmentDetailModel.fromJson(detailJson(verdict: {
        'verdict_id': 'v1',
        'verdict_status': 'Reject',
        'comment': 'Glare caused a false positive.',
        'decided_at': '2026-11-21T06:15:30Z',
      }));
      expect(d.verdict!.status, VerdictModel.reject);
      expect(d.verdict!.isConfirm, isFalse);
      expect(d.verdict!.comment, 'Glare caused a false positive.');
      expect(d.verdict!.decidedAt, isNotNull);
    });
  });

  group('mappers', () {
    test('risk level text from the server', () {
      expect(riskLevelFromApi('Low'), RiskLevel.low);
      expect(riskLevelFromApi('Moderate'), RiskLevel.moderate);
      expect(riskLevelFromApi('High'), RiskLevel.high);
      expect(riskLevelFromApi('high'), RiskLevel.high);
      expect(riskLevelFromApi('something else'), isNull);
      expect(riskLevelFromApi(null), isNull);
    });

    test('surface_type values map to the 5 app surfaces', () {
      expect(bodySurfaceFromApi('oral_cavity'), BodySurface.oral);
      expect(bodySurfaceFromApi('fingernails'), BodySurface.nails);
      expect(bodySurfaceFromApi('conjunctiva'), BodySurface.conjunctiva);
      expect(bodySurfaceFromApi('tongue'), BodySurface.tongue);
      expect(bodySurfaceFromApi('palm'), BodySurface.palm);
      expect(bodySurfaceFromApi('knee'), isNull);
    });

    test('condition codes become readable labels', () {
      const a = ConditionPredictionModel(conditionCode: 'ANEMIA', riskScore: 0, confidence: 0);
      const b = ConditionPredictionModel(conditionCode: 'PALMAR_ERYTHEMA', riskScore: 0, confidence: 0);
      expect(a.label, 'Anemia');
      expect(b.label, 'Palmar erythema');
    });
  });
}
