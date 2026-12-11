import 'package:glance_app/core/network/api_exception.dart';

/// Result of the backend's 6-class MobileNetV3 surface validator
/// (classes: palm, nail, tongue, eye, oral, other; default threshold 0.75).
///
/// The model runs ONLY on the server. Flutter just reads its verdict from:
///  * `POST /assessments/validate-surface` (200 body, Option A pre-check), or
///  * `POST /assessments/{id}/images` (HTTP 422 `detail`, Option B rejection).
class SurfaceValidationResult {
  const SurfaceValidationResult({
    required this.isValid,
    this.reason,
    this.expectedSurface,
    this.detectedSurface,
    this.confidence,
    this.threshold,
  });

  final bool isValid;

  /// Human-readable explanation from the server (`reason` / `message`).
  final String? reason;

  /// API surface the photo was meant for, e.g. `fingernails`.
  final String? expectedSurface;

  /// Validator class that was detected, e.g. `palm`, `nail`, `other`.
  final String? detectedSurface;

  /// 0..1 confidence of [detectedSurface].
  final double? confidence;

  /// 0..1 acceptance threshold (default 0.75 on the server).
  final double? threshold;

  static const double defaultThreshold = 0.75;

  /// Parses the 200 body of `/validate-surface`. Accepts either flat keys or
  /// a nested `validation` object, and both `confidence`/`detected_confidence`.
  factory SurfaceValidationResult.fromJson(Map<String, dynamic> json) {
    final m = json['validation'] is Map ? Map<String, dynamic>.from(json['validation'] as Map) : json;
    return SurfaceValidationResult(
      isValid: m['is_valid'] == true,
      reason: (m['reason'] ?? m['message'])?.toString(),
      expectedSurface: (m['expected_surface'] ?? m['surface_type'])?.toString(),
      detectedSurface: (m['detected_surface'] ?? m['detected_class'] ?? m['predicted_class'])?.toString(),
      confidence: _toDouble(m['confidence'] ?? m['detected_confidence']),
      threshold: _toDouble(m['threshold']),
    );
  }

  /// Returns the rejection carried by an HTTP 422 from the image upload, or
  /// null when the 422 is something else (e.g. a FastAPI form-field error,
  /// whose `detail` is a LIST, not an object).
  static SurfaceValidationResult? fromRejection(ApiException e) {
    if (e.statusCode != 422) return null;
    final d = e.details;
    if (d == null) return null;
    final looksLikeValidator = d.containsKey('expected_surface') ||
        d.containsKey('detected_surface') ||
        d.containsKey('confidence') ||
        d.containsKey('is_valid') ||
        d.containsKey('message');
    if (!looksLikeValidator) return null;
    final parsed = SurfaceValidationResult.fromJson(d);
    return SurfaceValidationResult(
      isValid: false, // a 422 is ALWAYS a rejection, whatever the body says
      reason: parsed.reason ?? e.message,
      expectedSurface: parsed.expectedSurface,
      detectedSurface: parsed.detectedSurface,
      confidence: parsed.confidence,
      threshold: parsed.threshold,
    );
  }

  /// True when the model was not confident enough (vs. a wrong body part).
  bool get lowConfidence =>
      confidence != null && confidence! < (threshold ?? defaultThreshold);

  /// Message shown to the clinician, always ending with a recapture prompt.
  String get userMessage {
    final buf = StringBuffer();
    final r = reason?.trim();
    if (r != null && r.isNotEmpty) {
      buf.write(r.endsWith('.') ? r : '$r.');
    } else if (detectedSurface == 'other') {
      buf.write('No clinical body surface was detected in this photo.');
    } else if (detectedSurface != null && expectedSurface != null) {
      buf.write('This looks like ${validatorClassLabel(detectedSurface!)}, '
          'not ${apiSurfaceLabel(expectedSurface!)}.');
    } else {
      buf.write('This photo did not pass the surface check.');
    }
    if (confidence != null) {
      final pct = (confidence! * 100).round();
      final th = ((threshold ?? defaultThreshold) * 100).round();
      buf.write(' (confidence $pct%, required $th%)');
    }
    buf.write(' Please recapture this surface.');
    return buf.toString();
  }

  static double? _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}

/// Validator class -> readable text ("nail" -> "a fingernail").
String validatorClassLabel(String c) => switch (c.toLowerCase()) {
      'palm' => 'a palm',
      'nail' || 'fingernails' => 'a fingernail',
      'tongue' => 'a tongue',
      'eye' || 'conjunctiva' => 'an eye',
      'oral' || 'oral_cavity' => 'an oral cavity',
      'other' => 'a non-clinical object',
      _ => c,
    };

/// API surface_type -> readable text ("fingernails" -> "a fingernail").
String apiSurfaceLabel(String s) => validatorClassLabel(s);
