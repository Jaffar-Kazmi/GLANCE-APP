// The result blocks from the model inference service (one block per photo):
// parsing, the anemia word, History filter and the Results screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/domain/usecases/filter_history.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';

import '../helpers/fake_api.dart';

Map<String, dynamic> nailBlock({double p = 0.5612, bool anemiaHeatmap = true}) => {
      'surface': 'nail',
      'risk_level': 'Moderate',
      'risk_source': 'anemia',
      'result_labels': ['Anemia'],
      'disease': {
        'label': 'Healthy_Nail',
        'probabilities': {'Healthy_Nail': 0.99, 'ALM': 0.01},
        'confidence': 0.99,
        'uncertainty': 0.02,
        'heatmap': 'nail_disease_p1',
      },
      'anemia': {
        'call': 'Anemic',
        'p_anemic': p,
        'uncertainty': 0.12,
        'heatmap': anemiaHeatmap ? 'nail_anemia_p1' : '',
        'heatmap_available': anemiaHeatmap,
      },
      'quality': {'ok': true, 'message': null},
      'disclaimer': 'AI-assisted pre-screening only, not a diagnosis',
      'photo_id': 'p1',
    };

Map<String, dynamic> oralBlock() => {
      'surface': 'oral',
      'risk_level': 'High',
      'risk_source': 'disease',
      'result_labels': ['OCA'],
      'disease': {
        'label': 'OCA',
        'probabilities': {'OCA': 0.8, 'Healthy': 0.2},
        'confidence': 0.8,
        'uncertainty': 0.3,
        'heatmap': 'oral_disease_p2',
      },
      'anemia': null,
      'quality': {'ok': true, 'message': null},
      'disclaimer': 'AI-assisted pre-screening only, not a diagnosis',
      'photo_id': 'p2',
    };

AssessmentDetailModel detailWith(List<Map<String, dynamic>> blocks, {String risk = 'Moderate'}) {
  final json = detailJson(risk: risk);
  json['ai_result'] = {
    'result_id': 'r1',
    'model_version': 'glance-models-v1',
    'risk_level': risk,
    'uncertainty': 0.3,
    'needs_referral': risk == 'High',
    'surfaces': blocks,
    'predictions': [],
  };
  return AssessmentDetailModel.fromJson(json);
}

void main() {
  group('anemia word', () {
    test('boundaries: Unlikely < 35%, Possible 35% to < 65%, Likely >= 65%', () {
      expect(anemiaWord(0.0), 'Unlikely');
      expect(anemiaWord(0.3499), 'Unlikely');
      expect(anemiaWord(0.35), 'Possible');
      expect(anemiaWord(0.6499), 'Possible');
      expect(anemiaWord(0.65), 'Likely');
      expect(anemiaWord(1.0), 'Likely');
    });
  });

  group('condition names', () {
    test('new class names are shown in plain words', () {
      expect(conditionLabel('Healthy_Nail'), 'Healthy');
      expect(conditionLabel('Healthy'), 'Healthy');
      expect(conditionLabel('ALM'), 'ALM');
      expect(conditionLabel('OPMD'), 'OPMD');
      expect(conditionLabel('Blue_Finger'), 'Blue finger');
      expect(conditionLabel('Nail_Psoriasis'), 'Nail psoriasis');
      expect(conditionLabel('Uveitis'), 'Uveitis');
    });

    test('old codes still work', () {
      expect(conditionLabel('ANEMIA'), 'Anemia');
      expect(conditionLabel('PALMAR_ERYTHEMA'), 'Palmar erythema');
    });

    test('Healthy_Nail and Healthy share one filter code', () {
      expect(conditionCode('Healthy_Nail'), 'HEALTHY');
      expect(conditionCode('Healthy'), 'HEALTHY');
      expect(kConditionCodes, contains('ALM'));
    });
  });

  group('result block parsing', () {
    test('nail block: anemia part, disease part and risk', () {
      final ai = detailWith([nailBlock()]).aiResult!;
      expect(ai.hasSurfaceBlocks, isTrue);
      final s = ai.surfaces.single;
      expect(s.surface, 'nail');
      expect(s.bodySurface, BodySurface.nails);
      expect(s.surfaceType, 'fingernails');
      expect(s.risk, RiskLevel.moderate);
      expect(s.resultLabels, ['Anemia']);
      expect(s.resultText, 'Anemia');
      expect(s.disease!.isHealthy, isTrue);
      expect(s.disease!.displayLabel, 'Healthy');
      expect(s.disease!.confidence, closeTo(0.99, 1e-9));
      expect(s.anemia!.isAnemic, isTrue);
      expect(s.anemia!.percent, 56);
      expect(s.anemia!.word, 'Possible');
      expect(s.photoId, 'p1');
    });

    test('oral block has no anemia part', () {
      final s = detailWith([oralBlock()], risk: 'High').aiResult!.surfaces.single;
      expect(s.anemia, isNull);
      expect(s.bodySurface, BodySurface.oral);
      expect(s.surfaceType, 'oral_cavity');
      expect(s.risk, RiskLevel.high);
    });

    test('heatmaps are built from the blocks and point at the stored photo', () {
      final ai = detailWith([nailBlock(), oralBlock()]).aiResult!;
      expect(ai.heatmaps.map((h) => h.heatmapId), ['nail_disease_p1', 'nail_anemia_p1', 'oral_disease_p2']);
      final first = ai.heatmaps.first;
      expect(first.surfaceType, 'fingernails');
      expect(first.imageId, 'p1');
      expect(first.kind, 'disease');
      expect(first.title, 'Disease model heatmap');
      expect(ai.heatmaps[1].title, 'Anemia model heatmap');
    });

    test('no anemia heatmap when the server says it is not available', () {
      final ai = detailWith([nailBlock(anemiaHeatmap: false)]).aiResult!;
      expect(ai.heatmaps.map((h) => h.heatmapId), ['nail_disease_p1']);
    });

    test('old results (predictions + heatmaps) still open', () {
      final ai = detail().aiResult!;
      expect(ai.hasSurfaceBlocks, isFalse);
      expect(ai.topPrediction, isNotNull);
      expect(ai.heatmaps, hasLength(1));
      expect(ai.heatmaps.first.title, isNull);
    });
  });

  group('History', () {
    AssessmentSummaryModel row(Map<String, dynamic> extra) => AssessmentSummaryModel.fromJson({
          'assessment_id': 'a',
          'session_code': 'PAT-1',
          'status': 'completed',
          'patient_code': 'SG63AF',
          'patient_name': 'Ali',
          'risk_level': 'Moderate',
          'created_at': '2026-11-21T06:10:00Z',
          ...extra,
        });

    test('result_labels become the row text', () {
      final r = row({'result_labels': ['Anemia', 'ALM']});
      expect(r.topConditionLabel, 'Anemia, ALM');
      expect(r.conditionCodes, {'ANEMIA', 'ALM'});
    });

    test('old rows still use top_condition', () {
      final r = row({'top_condition': 'anemia'});
      expect(r.topConditionLabel, 'Anemia');
      expect(r.conditionCodes, {'ANEMIA'});
    });

    test('a row matches when ANY of its labels is selected', () {
      final r = row({'result_labels': ['Anemia', 'ALM']});
      expect(HistoryFilter(conditions: {'ALM'}).matches(r), isTrue);
      expect(HistoryFilter(conditions: {'ANEMIA'}).matches(r), isTrue);
      expect(HistoryFilter(conditions: {'CATARACT', 'ALM'}).matches(r), isTrue);
      expect(HistoryFilter(conditions: {'CATARACT'}).matches(r), isFalse);
    });

    test('Healthy_Nail rows are found with the Healthy filter', () {
      final r = row({'result_labels': ['Healthy_Nail']});
      expect(HistoryFilter(conditions: {'HEALTHY'}).matches(r), isTrue);
    });
  });

  group('Results screen', () {
    Future<void> pump(WidgetTester tester, AssessmentDetailModel d) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: ResultsPage(assessmentId: 'a1', initial: d, api: FakeResultApi(), readOnly: true),
      ));
      await tester.pump();
    }

    testWidgets('nail card: result, disease part, anemia word and percentage, caption', (tester) async {
      await pump(tester, detailWith([nailBlock()]));
      expect(find.text('Results by surface'), findsOneWidget);
      expect(find.byKey(const ValueKey('surface-card-nail')), findsOneWidget);
      expect(find.byKey(const ValueKey('result-text-nail')), findsOneWidget);
      expect(find.byKey(const ValueKey('disease-part-nail')), findsOneWidget);
      expect(find.byKey(const ValueKey('anemia-part-nail')), findsOneWidget);
      expect(find.text('Possible · 56%'), findsOneWidget);
      expect(find.text('Confidence 99%'), findsOneWidget);
      expect(find.text('Disease model heatmap'), findsOneWidget);
      expect(find.text('Anemia model heatmap'), findsOneWidget);
      // every heatmap carries the caption
      expect(find.byKey(const ValueKey('heatmap-caption')), findsNWidgets(2));
    });

    testWidgets('oral card has no anemia part', (tester) async {
      await pump(tester, detailWith([oralBlock()], risk: 'High'));
      expect(find.byKey(const ValueKey('surface-card-oral')), findsOneWidget);
      expect(find.byKey(const ValueKey('anemia-part-oral')), findsNothing);
      expect(find.text('OCA'), findsWidgets);
    });

    testWidgets('no hemoglobin number anywhere', (tester) async {
      await pump(tester, detailWith([nailBlock()]));
      expect(find.textContaining('g/dL'), findsNothing);
      expect(find.textContaining('Hb'), findsNothing);
    });

    testWidgets('limits page opens from the link and from the info icon', (tester) async {
      await pump(tester, detailWith([nailBlock()]));
      await tester.tap(find.byKey(const ValueKey('results-info')));
      await tester.pumpAndSettle();
      expect(find.text('About these results'), findsWidgets);
      expect(find.byKey(const ValueKey('model-limits-list')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      final link = find.byKey(const ValueKey('results-limits-link'));
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('model-limits-list')), findsOneWidget);
    });

    testWidgets('old format still shows Predicted condition', (tester) async {
      await pump(tester, detail());
      expect(find.text('Predicted condition'), findsOneWidget);
      expect(find.text('Results by surface'), findsNothing);
    });
  });
}
