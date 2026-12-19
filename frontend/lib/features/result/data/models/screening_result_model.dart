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

/// Condition codes the model reports (FR-1.40 condition categories).
const List<String> kConditionCodes = ['ANEMIA', 'JAUNDICE', 'CYANOSIS', 'DEHYDRATION', 'PALMAR_ERYTHEMA'];

/// "PALMAR_ERYTHEMA" -> "Palmar erythema".
String conditionLabel(String code) {
  final words = code.toLowerCase().split('_').where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return code;
  final text = words.join(' ');
  return text[0].toUpperCase() + text.substring(1);
}

/// "Nail psoriasis" / "Nail_Psoriasis" / "Anemia" -> "NAIL_PSORIASIS" / "ANEMIA"
/// (the code the History filter compares; inverse of [conditionLabel]).
String conditionCode(String label) =>
    label.trim().toUpperCase().replaceAll(RegExp(r'[\s\-]+'), '_');

/// 'oral_cavity' (server) -> [BodySurface.oral] (app). Null if unknown.
BodySurface? bodySurfaceFromApi(String value) {
  for (final s in BodySurface.values) {
    if (surfaceApiValue(s) == value) return s;
  }
  return null;
}

/// Model class names that mean "nothing found".
bool isHealthyLabel(String? label) {
  final l = (label ?? '').trim().toLowerCase();
  return l.isEmpty || l.startsWith('healthy') || l == 'normal' || l == 'non_anemic' || l == 'non-anemic' || l == 'not anemic';
}

const Map<String, String> _kReadableLabels = {
  'ALM': 'Acral lentiginous melanoma (ALM)',
  'OCA': 'Oral cancer (OCA)',
  'OPMD': 'Oral potentially malignant disorder (OPMD)',
  'ANEMIA': 'Anemia',
};

/// Raw model class -> readable name. "Nail_Psoriasis" -> "Nail psoriasis",
/// "Healthy_Nail" -> "Healthy", "ALM" -> "Acral lentiginous melanoma (ALM)".
String readableFinding(String raw) {
  if (isHealthyLabel(raw)) return 'Healthy';
  final known = _kReadableLabels[raw.trim().toUpperCase()];
  if (known != null) return known;
  return conditionLabel(raw);
}

/// One finding shown on the Results screen and in the PDF.
class FindingModel {
  const FindingModel({required this.label, this.confidence, this.source = 'disease', this.anemiaWord});

  /// Raw label: a disease class (e.g. ALM), "Anemia" or "Healthy".
  final String label;

  /// 0..1: the disease model's top probability, or p_anemic for anemia.
  final double? confidence;

  /// disease | anemia | healthy
  final String source;

  /// Unlikely / Possible / Likely (anemia only).
  final String? anemiaWord;

  bool get isHealthy => source == 'healthy';
  String get name => readableFinding(label);
}

/// "Anemic"/p_anemic -> Unlikely (<35%), Possible (35-65%), Likely (>=65%).
String anemiaWord(double p) => p >= 0.65 ? 'Likely' : (p >= 0.35 ? 'Possible' : 'Unlikely');

/// Combines the two models of one photo (disease model + anemia model):
///  * one says healthy, the other finds a disease -> only the disease
///  * both find something (and it is different)  -> both
///  * both find the same thing                    -> it once
///  * both say healthy                            -> one "Healthy"
List<FindingModel> combineFindings(List<FindingModel> parts) {
  final out = <FindingModel>[];
  for (final f in parts) {
    if (f.isHealthy) continue;
    if (out.any((o) => o.label.toLowerCase() == f.label.toLowerCase())) continue;
    out.add(f);
  }
  if (out.isEmpty) {
    final healthy = parts.where((f) => f.isHealthy).toList();
    return [healthy.isNotEmpty ? healthy.first : const FindingModel(label: 'Healthy', source: 'healthy')];
  }
  return out;
}

/// One block of `ai_result.surfaces` (one photo, two models).
class SurfaceResultModel {
  const SurfaceResultModel({
    required this.surface,
    required this.riskLevelText,
    required this.diseaseLabel,
    this.diseaseConfidence,
    this.anemiaCall,
    this.pAnemic,
    this.photoId,
  });

  final String surface; // oral | nail | eye (or oral_cavity | fingernails | conjunctiva)
  final String riskLevelText;
  final String diseaseLabel;
  final double? diseaseConfidence;
  final String? anemiaCall; // Anemic | Normal | null (oral has no anemia model)
  final double? pAnemic;
  final String? photoId;

  bool get anemic => (anemiaCall ?? '').trim().toLowerCase() == 'anemic';

  /// The findings of this photo after combining the two models.
  List<FindingModel> get findings {
    final parts = <FindingModel>[
      isHealthyLabel(diseaseLabel)
          ? FindingModel(label: 'Healthy', confidence: diseaseConfidence, source: 'healthy')
          : FindingModel(label: diseaseLabel, confidence: diseaseConfidence),
      if (anemiaCall != null)
        anemic
            ? FindingModel(
                label: 'Anemia',
                confidence: pAnemic,
                source: 'anemia',
                anemiaWord: pAnemic == null ? null : anemiaWord(pAnemic!),
              )
            : const FindingModel(label: 'Healthy', source: 'healthy'),
    ];
    return combineFindings(parts);
  }

  factory SurfaceResultModel.fromJson(Map<String, dynamic> json) {
    final disease = json['disease'] is Map ? Map<String, dynamic>.from(json['disease'] as Map) : const <String, dynamic>{};
    final anemia = json['anemia'] is Map ? Map<String, dynamic>.from(json['anemia'] as Map) : null;
    return SurfaceResultModel(
      surface: json['surface']?.toString() ?? '',
      riskLevelText: json['risk_level']?.toString() ?? '',
      diseaseLabel: disease['label']?.toString() ?? '',
      diseaseConfidence: (disease['confidence'] as num?)?.toDouble(),
      anemiaCall: anemia?['call']?.toString(),
      pAnemic: (anemia?['p_anemic'] as num?)?.toDouble(),
      photoId: json['photo_id']?.toString(),
    );
  }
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
  String get label => conditionLabel(conditionCode);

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
    this.uncertainty,
    this.titleText,
  });

  final String heatmapId;

  /// Optional title from the server.
  final String? titleText;
  final String imageId;
  final String surfaceType; // e.g. conjunctiva
  final double? contribution; // 0..1, share of this surface in the result
  final double? uncertainty; // 0..1, model uncertainty for this surface (FR-1.33)

  BodySurface? get surface => bodySurfaceFromApi(surfaceType);
  String get surfaceLabel => surface?.label ?? surfaceType;

  /// Card title: which model made this heatmap. New heatmap ids look like
  /// nail_disease_<photo id> / nail_anemia_<photo id>. Null for old ids.
  String? get title {
    if (titleText != null && titleText!.trim().isNotEmpty) return titleText;
    final id = heatmapId.toLowerCase();
    if (id.contains('_anemia_')) return '$surfaceLabel · Anemia model';
    if (id.contains('_disease_')) return '$surfaceLabel · Disease model';
    return null;
  }

  factory HeatmapModel.fromJson(Map<String, dynamic> json) => HeatmapModel(
        heatmapId: json['heatmap_id'].toString(),
        imageId: json['image_id']?.toString() ?? '',
        surfaceType: json['surface_type']?.toString() ?? '',
        contribution: (json['surface_contribution'] as num?)?.toDouble(),
        uncertainty: (json['surface_uncertainty'] as num?)?.toDouble(),
        titleText: json['title']?.toString(),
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
    this.surfaces = const [],
  });

  final String resultId;
  final String modelVersion;
  final String riskLevelText; // Low | Moderate | High
  final double uncertainty; // 0..1
  final bool needsReferral;
  final List<ConditionPredictionModel> predictions;
  final List<HeatmapModel> heatmaps;

  /// One block per photo from the two models (new backend). Empty for old results.
  final List<SurfaceResultModel> surfaces;

  /// What the Results screen and the PDF show: the two models combined
  /// (see [combineFindings]), over all photos. Empty for old results,
  /// which still use [topPrediction].
  List<FindingModel> get findings =>
      surfaces.isEmpty ? const [] : combineFindings([for (final s in surfaces) ...s.findings]);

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
        surfaces: [
          for (final e in (json['surfaces'] as List<dynamic>? ?? const []))
            if (e is Map) SurfaceResultModel.fromJson(Map<String, dynamic>.from(e)),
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
