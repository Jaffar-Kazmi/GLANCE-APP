import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/features/assessment/data/models/assessment_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/result/data/models/verdict_model.dart';

/// "Low" / "Moderate" / "High" (server) -> [RiskLevel] (app). Null if unknown.
RiskLevel? riskLevelFromApi(String? value) {
  switch (value?.trim().toLowerCase()) {
    case 'low':
      return RiskLevel.low;
    case 'moderate':
      return RiskLevel.moderate;
    case 'high':
      return RiskLevel.high;
  }
  return null;
}

/// 'oral_cavity' (server) -> [BodySurface.oral] (app). Null if unknown.
BodySurface? bodySurfaceFromApi(String value) {
  for (final s in BodySurface.values) {
    if (surfaceApiValue(s) == value) return s;
  }
  return null;
}

double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;

/// One row of `ai_result.predictions`.
class ConditionPredictionModel {
  const ConditionPredictionModel({
    required this.conditionCode,
    required this.riskScore,
    required this.confidence,
  });

  final String conditionCode; // ANEMIA, JAUNDICE, CYANOSIS, DEHYDRATION, PALMAR_ERYTHEMA
  final double riskScore; // 0..1
  final double confidence; // 0..1

  /// "PALMAR_ERYTHEMA" -> "Palmar erythema"
  String get label {
    final words = conditionCode.toLowerCase().split('_').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return conditionCode;
    final text = words.join(' ');
    return text[0].toUpperCase() + text.substring(1);
  }

  factory ConditionPredictionModel.fromJson(Map<String, dynamic> json) => ConditionPredictionModel(
        conditionCode: json['condition_code']?.toString() ?? '',
        riskScore: _num(json['risk_score']),
        confidence: _num(json['confidence']),
      );
}

/// One row of `ai_result.heatmaps` (a Grad-CAM overlay for one surface).
class HeatmapModel {
  const HeatmapModel({
    required this.heatmapId,
    required this.imageId,
    required this.surfaceType,
    this.contribution,
  });

  final String heatmapId;
  final String imageId;
  final String surfaceType; // e.g. conjunctiva
  final double? contribution; // 0..1, share of this surface in the result

  BodySurface? get surface => bodySurfaceFromApi(surfaceType);
  String get surfaceLabel => surface?.label ?? surfaceType;

  factory HeatmapModel.fromJson(Map<String, dynamic> json) => HeatmapModel(
        heatmapId: json['heatmap_id'].toString(),
        imageId: json['image_id']?.toString() ?? '',
        surfaceType: json['surface_type']?.toString() ?? '',
        contribution: (json['surface_contribution'] as num?)?.toDouble(),
      );
}

/// The decrypted `ai_result` object.
class AiResultModel {
  const AiResultModel({
    required this.resultId,
    required this.modelVersion,
    required this.riskLevelText,
    required this.uncertainty,
    required this.needsReferral,
    required this.predictions,
    required this.heatmaps,
  });

  final String resultId;
  final String modelVersion;
  final String riskLevelText; // Low | Moderate | High
  final double uncertainty; // 0..1
  final bool needsReferral;
  final List<ConditionPredictionModel> predictions;
  final List<HeatmapModel> heatmaps;

  RiskLevel? get risk => riskLevelFromApi(riskLevelText);

  /// The ONE disease the model predicts for this surface: the highest risk
  /// score (ties: higher confidence). Null when there are no predictions.
  ConditionPredictionModel? get topPrediction {
    if (predictions.isEmpty) return null;
    return predictions.reduce((a, b) {
      if (b.riskScore != a.riskScore) return b.riskScore > a.riskScore ? b : a;
      return b.confidence > a.confidence ? b : a;
    });
  }

  factory AiResultModel.fromJson(Map<String, dynamic> json) => AiResultModel(
        resultId: json['result_id']?.toString() ?? '',
        modelVersion: json['model_version']?.toString() ?? '',
        riskLevelText: json['risk_level']?.toString() ?? '',
        uncertainty: _num(json['uncertainty']),
        needsReferral: json['needs_referral'] as bool? ?? false,
        predictions: [
          for (final e in (json['predictions'] as List<dynamic>? ?? const []))
            ConditionPredictionModel.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        heatmaps: [
          for (final e in (json['heatmaps'] as List<dynamic>? ?? const []))
            HeatmapModel.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
      );
}

/// Response of GET /v1/assessments/{id}.
class AssessmentDetailModel {
  const AssessmentDetailModel({
    required this.assessmentId,
    required this.sessionCode,
    required this.status,
    required this.patientId,
    required this.patientCode,
    required this.patientName,
    required this.patientAge,
    required this.patientSex,
    this.createdAt,
    this.aiResult,
    this.verdict,
    this.uploadedSurfaces = const {},
  });

  final String assessmentId;
  final String sessionCode;

  /// Photos already stored on the server: surface -> image_id
  /// (GET /images/{image_id} returns the decrypted photo).
  final Map<BodySurface, String> uploadedSurfaces;

  /// draft | images_uploaded | analyzing | completed | failed
  final String status;
  final String patientId;
  final String patientCode;
  final String patientName;
  final int patientAge;
  final String patientSex;
  final DateTime? createdAt;
  final AiResultModel? aiResult;
  final VerdictModel? verdict;

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get isAnalyzing => status == 'analyzing';

  factory AssessmentDetailModel.fromJson(Map<String, dynamic> json) {
    final ai = json['ai_result'];
    final verdict = json['verdict'];
    return AssessmentDetailModel(
      assessmentId: json['assessment_id'].toString(),
      sessionCode: json['session_code']?.toString() ?? '',
      status: json['status']?.toString() ?? 'draft',
      patientId: json['patient_id']?.toString() ?? '',
      patientCode: json['patient_code']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? '',
      patientAge: (json['patient_age'] as num?)?.toInt() ?? 0,
      patientSex: json['patient_sex']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal(),
      aiResult: ai is Map ? AiResultModel.fromJson(Map<String, dynamic>.from(ai)) : null,
      verdict: verdict is Map ? VerdictModel.fromJson(Map<String, dynamic>.from(verdict)) : null,
      uploadedSurfaces: {
        for (final e in (json['uploaded_surfaces'] as List<dynamic>? ?? const []))
          if (e is Map && bodySurfaceFromApi(e['surface_type']?.toString() ?? '') != null)
            bodySurfaceFromApi(e['surface_type'].toString())!: e['image_id'].toString(),
      },
    );
  }
}
