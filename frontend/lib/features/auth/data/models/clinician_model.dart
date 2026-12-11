/// Response of GET /v1/me
class ClinicianModel {
  const ClinicianModel({
    required this.clinicianId,
    required this.fullName,
    required this.email,
    required this.emailVerified,
    required this.pushEnabled,
  });

  final String clinicianId;
  final String fullName;
  final String email;
  final bool emailVerified;
  final bool pushEnabled;

  factory ClinicianModel.fromJson(Map<String, dynamic> json) => ClinicianModel(
        clinicianId: json['clinician_id']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        emailVerified: json['email_verified'] as bool? ?? false,
        pushEnabled: json['push_enabled'] as bool? ?? true,
      );
}
