import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

/// The value the backend expects in `surface_type`.
String surfaceApiValue(BodySurface s) => switch (s) {
      BodySurface.oral => 'oral_cavity',
      BodySurface.nails => 'fingernails',
      BodySurface.conjunctiva => 'conjunctiva',
      BodySurface.tongue => 'tongue',
      BodySurface.palm => 'palm',
    };

/// Response of POST /v1/assessments
class AssessmentModel {
  const AssessmentModel({
    required this.assessmentId,
    required this.patientId,
    required this.sessionCode,
    required this.status,
  });

  final String assessmentId;
  final String patientId;
  final String sessionCode; // e.g. PAT-20261119-001
  final String status; // draft | images_uploaded | completed

  factory AssessmentModel.fromJson(Map<String, dynamic> json) => AssessmentModel(
        assessmentId: json['assessment_id'].toString(),
        patientId: json['patient_id']?.toString() ?? '',
        sessionCode: json['session_code']?.toString() ?? '',
        status: json['status']?.toString() ?? 'draft',
      );
}
