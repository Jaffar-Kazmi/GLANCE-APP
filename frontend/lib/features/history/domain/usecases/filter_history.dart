import 'package:flutter/material.dart' show DateTimeRange;
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';

/// FR-1.40: filter past screenings by date range, patient identifier or
/// condition category (what the models found, e.g. Anemia). The risk
/// level filter is kept as an extra. All filters combine (AND).
/// Pure function, so it is unit-tested without widgets.
class HistoryFilter {
  const HistoryFilter({
    this.range,
    this.patientId = '',
    this.conditions = const {},
    this.risks = const {},
  });

  /// Inclusive on both days (local time).
  final DateTimeRange? range;

  /// Patient identifier (6-character patient code). Part of the code is
  /// enough; case is ignored. Empty = any patient.
  final String patientId;

  /// Condition codes, e.g. {ANEMIA}. Empty = all conditions.
  final Set<String> conditions;

  /// Empty = all risk levels.
  final Set<RiskLevel> risks;

  bool get isActive => range != null || patientId.trim().isNotEmpty || conditions.isNotEmpty || risks.isNotEmpty;

  HistoryFilter copyWith({
    DateTimeRange? range,
    bool clearRange = false,
    String? patientId,
    Set<String>? conditions,
    Set<RiskLevel>? risks,
  }) =>
      HistoryFilter(
        range: clearRange ? null : (range ?? this.range),
        patientId: patientId ?? this.patientId,
        conditions: conditions ?? this.conditions,
        risks: risks ?? this.risks,
      );

  bool matches(AssessmentSummaryModel r) {
    final range = this.range;
    if (range != null) {
      final start = DateTime(range.start.year, range.start.month, range.start.day);
      final endExclusive = DateTime(range.end.year, range.end.month, range.end.day).add(const Duration(days: 1));
      if (r.createdAt.isBefore(start) || !r.createdAt.isBefore(endExclusive)) return false;
    }
    final id = patientId.trim().toUpperCase();
    if (id.isNotEmpty && !r.patientCode.toUpperCase().contains(id)) return false;
    if (conditions.isNotEmpty) {
      // A row matches when ANY of its result labels is selected
      // (e.g. an [Anemia, ALM] row shows under both Anemia and ALM).
      if (!r.conditionCodes.any(conditions.contains)) return false;
    }
    if (risks.isNotEmpty) {
      final risk = r.risk;
      if (risk == null || !risks.contains(risk)) return false;
    }
    return true;
  }

  /// Keeps newest-first order (FR-1.39).
  List<AssessmentSummaryModel> apply(List<AssessmentSummaryModel> rows) {
    final out = rows.where(matches).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }
}
