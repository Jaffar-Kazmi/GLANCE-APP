// Table 3.26 (Assessment History and Filtering): FR-1.39, FR-1.40.
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/domain/usecases/filter_history.dart';

AssessmentSummaryModel _row(String id, DateTime at, String? risk,
        {String code = 'A7K9P2', String? condition}) =>
    AssessmentSummaryModel(
      assessmentId: id,
      sessionCode: 'PAT-$id',
      status: 'completed',
      patientCode: code,
      patientName: 'Ali',
      createdAt: at,
      riskLevelText: risk,
      topCondition: condition,
    );

void main() {
  final rows = [
    _row('1', DateTime(2026, 11, 1, 9), 'Low'),
    _row('2', DateTime(2026, 11, 15, 23, 59), 'High'),
    _row('3', DateTime(2026, 12, 1, 0, 0), 'Moderate'),
    _row('4', DateTime(2026, 12, 10), null),
  ];

  test('no filter keeps everything, newest first (FR-1.39)', () {
    expect(const HistoryFilter().apply(rows).map((r) => r.assessmentId), ['4', '3', '2', '1']);
    expect(const HistoryFilter().isActive, isFalse);
  });

  test('date range is inclusive of both end days', () {
    final f = HistoryFilter(range: DateTimeRange(start: DateTime(2026, 11, 15), end: DateTime(2026, 12, 1)));
    expect(f.apply(rows).map((r) => r.assessmentId), ['3', '2']);
  });

  test('risk category filter (multi-select)', () {
    final f = HistoryFilter(risks: {RiskLevel.high, RiskLevel.low});
    expect(f.apply(rows).map((r) => r.assessmentId), ['2', '1']);
  });

  test('combined filters; unanalysed rows never match a risk filter', () {
    final f = HistoryFilter(
      range: DateTimeRange(start: DateTime(2026, 11, 1), end: DateTime(2026, 12, 31)),
      risks: {RiskLevel.moderate},
    );
    expect(f.apply(rows).map((r) => r.assessmentId), ['3']);
  });

  test('a range with no screenings returns empty', () {
    final f = HistoryFilter(range: DateTimeRange(start: DateTime(2025, 1, 1), end: DateTime(2025, 1, 31)));
    expect(f.apply(rows), isEmpty);
  });

  group('patient identifier and condition category (FR-1.40)', () {
    final mixed = [
      _row('a', DateTime(2026, 12, 1), 'High', code: 'A7K9P2', condition: 'ANEMIA'),
      _row('b', DateTime(2026, 12, 2), 'Low', code: 'B3X8Q1', condition: 'JAUNDICE'),
      _row('c', DateTime(2026, 12, 3), null, code: 'B3X8Q1'),
    ];

    test('patient ID matches part of the code, any case', () {
      expect(const HistoryFilter(patientId: 'b3x').apply(mixed).map((r) => r.assessmentId), ['c', 'b']);
      expect(const HistoryFilter(patientId: '  ').isActive, isFalse);
      expect(const HistoryFilter(patientId: 'ZZZ').apply(mixed), isEmpty);
    });

    test('condition category (multi-select); unanalysed rows never match', () {
      expect(const HistoryFilter(conditions: {'ANEMIA'}).apply(mixed).map((r) => r.assessmentId), ['a']);
      expect(const HistoryFilter(conditions: {'ANEMIA', 'JAUNDICE'}).apply(mixed).map((r) => r.assessmentId), ['b', 'a']);
    });

    test('patient ID + condition combine', () {
      const f = HistoryFilter(patientId: 'B3X8Q1', conditions: {'JAUNDICE'});
      expect(f.isActive, isTrue);
      expect(f.apply(mixed).map((r) => r.assessmentId), ['b']);
    });

    test('top_condition and surface_types are read from the API row', () {
      final r = AssessmentSummaryModel.fromJson({
        'assessment_id': 'x',
        'patient_code': 'A7K9P2',
        'created_at': '2026-12-01T10:00:00Z',
        'top_condition': 'PALMAR_ERYTHEMA',
        'surface_types': ['conjunctiva'],
      });
      expect(r.topCondition, 'PALMAR_ERYTHEMA');
      expect(r.topConditionLabel, 'Palmar erythema');
      expect(r.surfaceTypes, ['conjunctiva']);
    });
  });
}
