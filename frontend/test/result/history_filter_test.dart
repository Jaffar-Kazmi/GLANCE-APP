// Table 3.26 (Assessment History and Filtering): FR-1.39, FR-1.40.
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/domain/usecases/filter_history.dart';

AssessmentSummaryModel _row(String id, DateTime at, String? risk) => AssessmentSummaryModel(
      assessmentId: id,
      sessionCode: 'PAT-$id',
      status: 'completed',
      patientCode: 'A7K9P2',
      patientName: 'Ali',
      createdAt: at,
      riskLevelText: risk,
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
}
