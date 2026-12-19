import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';

Map<String, dynamic> block(String disease, {String? anemia, double p = 0.7, String surface = 'nail'}) => {
      'surface': surface,
      'risk_level': 'Moderate',
      'disease': {'label': disease, 'confidence': 0.91, 'uncertainty': 0.09},
      if (anemia != null) 'anemia': {'call': anemia, 'p_anemic': p, 'uncertainty': 0.3},
      'photo_id': 'p1',
    };

List<String> labels(Map<String, dynamic> b) =>
    AiResultModel.fromJson({'surfaces': [b]}).findings.map((f) => f.name).toList();

void main() {
  test('healthy + disease -> only the disease', () {
    expect(labels(block('Healthy_Nail', anemia: 'Anemic')), ['Anemia']);
    expect(labels(block('Onychomycosis', anemia: 'Normal')), ['Onychomycosis']);
  });

  test('two different diseases -> both', () {
    expect(labels(block('ALM', anemia: 'Anemic')), ['Acral lentiginous melanoma (ALM)', 'Anemia']);
    expect(labels(block('Nail_Psoriasis', anemia: 'Anemic')), ['Nail psoriasis', 'Anemia']);
  });

  test('both healthy -> one Healthy', () {
    expect(labels(block('Healthy_Nail', anemia: 'Normal')), ['Healthy']);
    expect(labels(block('Healthy', anemia: 'Normal', surface: 'eye')), ['Healthy']);
  });

  test('oral (one model only)', () {
    expect(labels(block('Healthy', surface: 'oral')), ['Healthy']);
    expect(labels(block('OCA', surface: 'oral')), ['Oral cancer (OCA)']);
  });

  test('same finding twice shows once', () {
    final f = combineFindings(const [
      FindingModel(label: 'ALM', confidence: 0.9),
      FindingModel(label: 'alm', confidence: 0.8),
    ]);
    expect(f.length, 1);
  });

  test('anemia confidence word', () {
    final f = AiResultModel.fromJson({'surfaces': [block('Healthy_Nail', anemia: 'Anemic', p: 0.5)]}).findings.single;
    expect(f.anemiaWord, 'Possible');
  });

  test('old results without surfaces still use topPrediction', () {
    final ai = AiResultModel.fromJson({
      'predictions': [
        {'condition_code': 'ANEMIA', 'risk_score': 0.8, 'confidence': 0.9}
      ]
    });
    expect(ai.findings, isEmpty);
    expect(ai.topPrediction!.conditionCode, 'ANEMIA');
  });

  test('heatmap title and condition code helpers', () {
    final h = HeatmapModel.fromJson({'heatmap_id': 'nail_anemia_abc', 'image_id': 'abc', 'surface_type': 'fingernails'});
    expect(h.title, contains('Anemia model'));
    expect(HeatmapModel.fromJson({'heatmap_id': '1234', 'surface_type': 'conjunctiva'}).title, isNull);
    expect(conditionCode('Nail psoriasis'), 'NAIL_PSORIASIS');
    expect(conditionCode('Anemia'), 'ANEMIA');
  });
}
