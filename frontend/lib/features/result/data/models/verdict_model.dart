/// Clinician decision, from POST /v1/assessments/{id}/verdict and from
/// the `verdict` object of GET /v1/assessments/{id}.
class VerdictModel {
  const VerdictModel({
    required this.verdictId,
    required this.status,
    this.comment,
    this.decidedAt,
  });

  static const String confirm = 'Confirm';
  static const String reject = 'Reject';

  final String verdictId;

  /// 'Confirm' or 'Reject'.
  final String status;
  final String? comment;
  final DateTime? decidedAt;

  bool get isConfirm => status == confirm;

  factory VerdictModel.fromJson(Map<String, dynamic> json) => VerdictModel(
        verdictId: json['verdict_id']?.toString() ?? '',
        status: json['verdict_status']?.toString() ?? confirm,
        comment: json['comment']?.toString(),
        decidedAt: DateTime.tryParse(json['decided_at']?.toString() ?? '')?.toLocal(),
      );
}
