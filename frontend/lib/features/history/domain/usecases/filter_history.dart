import 'package:flutter/material.dart' show DateTimeRange;
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';

/// FR-1.40: filter past screenings by date range and condition (risk)
/// category. Patient identifier filtering is the server-side search box.
/// Pure function, so it is unit-tested without widgets.
class HistoryFilter {
  const HistoryFilter({this.range, this.risks = const {}});

  /// Inclusive on both days (local time).
  final DateTimeRange? range;

  /// Empty = all categories.
  final Set<RiskLevel> risks;

  bool get isActive => range != null || risks.isNotEmpty;

  HistoryFilter copyWith({DateTimeRange? range, bool clearRange = false, Set<RiskLevel>? risks}) =>
      HistoryFilter(range: clearRange ? null : (range ?? this.range), risks: risks ?? this.risks);

  bool matches(AssessmentSummaryModel r) {
    final range = this.range;
    if (range != null) {
      final start = DateTime(range.start.year, range.start.month, range.start.day);
      final endExclusive = DateTime(range.end.year, range.end.month, range.end.day).add(const Duration(days: 1));
      if (r.createdAt.isBefore(start) || !r.createdAt.isBefore(endExclusive)) return false;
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
