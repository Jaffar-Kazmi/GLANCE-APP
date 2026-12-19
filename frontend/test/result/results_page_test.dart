// Table 3.24 / 3.27 on the Results screen: FR-1.37 disclaimer, FR-1.38 text, FR-1.42 export button.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';

import '../helpers/fake_dio.dart';

AssessmentDetailModel _detail({bool withAi = true, String risk = 'High'}) => AssessmentDetailModel.fromJson({
      'assessment_id': 'a1',
      'session_code': 'PAT-20261119-001',
      'status': withAi ? 'completed' : 'analyzing',
      'patient_code': 'A7K9P2',
      'patient_name': 'Ali',
      'patient_age': 40,
      'patient_sex': 'Male',
      if (withAi)
        'ai_result': {
          'risk_level': risk,
          'uncertainty': 0.2,
          'predictions': [
            {'condition_code': 'ANEMIA', 'risk_score': 0.8, 'confidence': 0.9},
            {'condition_code': 'JAUNDICE', 'risk_score': 0.1, 'confidence': 0.7},
          ],
          'heatmaps': [],
        },
    });

Future<void> _pump(WidgetTester tester, AssessmentDetailModel d) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final api = ResultRemoteDataSource(dio: fakeDio((o) => (status: 200, body: {})));
  await tester.pumpWidget(MaterialApp(home: ResultsPage(assessmentId: 'a1', initial: d, api: api, readOnly: true)));
  await tester.pump();
}

void main() {
  testWidgets('completed result: risk, FR-1.38 action, disclaimer and Export PDF', (tester) async {
    await _pump(tester, _detail());
    expect(find.text('High risk'), findsOneWidget);
    expect(find.text('Immediate specialist referral and definitive diagnostic testing recommended'), findsOneWidget);
    expect(find.textContaining('This tool provides AI-assisted pre-screening insights only'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-pdf')), findsOneWidget);
    expect(find.text('80%'), findsOneWidget); // FR-1.32 percentage
    expect(find.byKey(const ValueKey('save-pdf')), findsOneWidget);
    // one surface -> only the top predicted disease is shown
    expect(find.text('Predicted condition'), findsOneWidget);
    expect(find.text('Anemia'), findsOneWidget);
    expect(find.text('Jaundice'), findsNothing);
  });

  testWidgets('no AI result yet: never shows "Low risk", no export', (tester) async {
    await _pump(tester, _detail(withAi: false));
    expect(find.text('Low risk'), findsNothing);
    expect(find.text('Result pending'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-pdf')), findsNothing);
  });

  testWidgets('FR-1.33 uncertainty on each surface card; FR-1.57.1 verdict labels', (tester) async {
    final d = AssessmentDetailModel.fromJson({
      'assessment_id': 'a1',
      'session_code': 'PAT-20261119-001',
      'status': 'completed',
      'patient_code': 'A7K9P2',
      'patient_name': 'Ali',
      'patient_age': 40,
      'patient_sex': 'Male',
      'ai_result': {
        'risk_level': 'High',
        'uncertainty': 0.2,
        'predictions': [
          {'condition_code': 'ANEMIA', 'risk_score': 0.8, 'confidence': 0.9},
        ],
        'heatmaps': [
          {'heatmap_id': 'h1', 'image_id': 'i1', 'surface_type': 'conjunctiva', 'surface_uncertainty': 0.31},
          {'heatmap_id': 'h2', 'image_id': 'i2', 'surface_type': 'fingernails'}, // older row: falls back to overall
        ],
      },
    });
    await _pump(tester, d);
    expect(find.byKey(const ValueKey('surface-uncertainty-h1')), findsOneWidget);
    expect(find.text('Uncertainty: 31%'), findsOneWidget);
    expect(find.text('Uncertainty: 20%'), findsOneWidget);
    expect(find.text('Confirm AI Result'), findsOneWidget);
    expect(find.text('Reject AI Result'), findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
    await tester.pump(const Duration(seconds: 2)); // let heatmap loads finish
  });
}
