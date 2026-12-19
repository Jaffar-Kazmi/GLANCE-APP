import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/result/data/models/screening_result_model.dart';

/// One row of GET /v1/assessments (History tab).
class AssessmentSummaryModel {
  const AssessmentSummaryModel({
    required this.assessmentId,
    required this.sessionCode,
    required this.status,
    required this.patientCode,
    required this.patientName,
    required this.createdAt,
    this.riskLevelText,
    this.verdictStatus,
    this.topCondition,
    this.resultLabels = const [],
    this.surfaceTypes = const [],
  });

  final String assessmentId;
  final String sessionCode; // PAT-20261121-001
  final String status;
  final String patientCode; // 6 characters
  final String patientName; // decrypted by the server
  final String? riskLevelText; // Low | Moderate | High (null until analysed)
  final String? verdictStatus; // Confirm | Reject | null
  final DateTime createdAt;

  /// Top predicted condition code, e.g. ANEMIA (null until analysed).
  final String? topCondition;

  /// What the models found, e.g. [Anemia, ALM] or [Healthy]. Sent by the
  /// server as `result_labels` (empty for screenings saved before the models
  /// were connected; then [topCondition] is used).
  final List<String> resultLabels;

  /// Surfaces screened, e.g. [conjunctiva].
  final List<String> surfaceTypes;

  /// Condition codes of this row, e.g. {ANEMIA, ALM}. Used by the History filter.
  Set<String> get conditionCodes {
    if (resultLabels.isNotEmpty) return {for (final l in resultLabels) conditionCode(l)};
    final c = topCondition;
    return c == null ? const {} : {c.toUpperCase()};
  }

  /// "Anemia, ALM" (new) or "Palmar erythema" (old rows).
  String? get topConditionLabel {
    if (resultLabels.isNotEmpty) return resultLabels.map(conditionLabel).join(', ');
    return topCondition == null ? null : conditionLabel(topCondition!);
  }

  RiskLevel? get risk => riskLevelFromApi(riskLevelText);
  bool get isCompleted => status == 'completed';

  factory AssessmentSummaryModel.fromJson(Map<String, dynamic> json) => AssessmentSummaryModel(
        assessmentId: json['assessment_id'].toString(),
        sessionCode: json['session_code']?.toString() ?? '',
        status: json['status']?.toString() ?? 'draft',
        patientCode: json['patient_code']?.toString() ?? '',
        patientName: json['patient_name']?.toString() ?? '',
        riskLevelText: json['risk_level']?.toString(),
        verdictStatus: json['verdict_status']?.toString(),
        topCondition: (json['top_condition'] as String?)?.toUpperCase(),
        resultLabels: [for (final l in (json['result_labels'] as List<dynamic>? ?? const [])) l.toString()],
        surfaceTypes: [for (final s in (json['surface_types'] as List<dynamic>? ?? const [])) s.toString()],
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      );
}
