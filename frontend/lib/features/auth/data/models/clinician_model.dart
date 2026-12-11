/// Response of GET /v1/me and PATCH /v1/me.
class ClinicianModel {
  const ClinicianModel({
    required this.clinicianId,
    required this.fullName,
    required this.email,
    required this.emailVerified,
    required this.pushEnabled,
    this.draftRemindersEnabled = true,
    this.phone = '',
    this.designation = '',
    this.institution = '',
    this.hasPassword = true,
  });

  final String clinicianId;
  final String fullName;
  final String email;
  final bool emailVerified;

  /// FR-1.18: assessment completion alerts (also gates FCM push on the server).
  final bool pushEnabled;

  /// FR-1.18: draft reminders.
  final bool draftRemindersEnabled;

  /// FR-1.17 contact details ('' when not set).
  final String phone;
  final String designation;
  final String institution;

  /// False for Google-only accounts: they have no password to change or confirm.
  final bool hasPassword;

  factory ClinicianModel.fromJson(Map<String, dynamic> json) => ClinicianModel(
        clinicianId: json['clinician_id']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        emailVerified: json['email_verified'] as bool? ?? false,
        pushEnabled: json['push_enabled'] as bool? ?? true,
        draftRemindersEnabled: json['draft_reminders_enabled'] as bool? ?? true,
        phone: json['phone']?.toString() ?? '',
        designation: json['designation']?.toString() ?? '',
        institution: json['institution']?.toString() ?? '',
        hasPassword: json['has_password'] as bool? ?? true,
      );
}
