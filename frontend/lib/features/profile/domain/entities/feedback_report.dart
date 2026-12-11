/// UC 44 (feedback / bug report) and UC 45 (optional screenshot).
enum FeedbackKind { feedback, bug }

extension FeedbackKindX on FeedbackKind {
  String get label => this == FeedbackKind.bug ? 'Bug report' : 'Feedback';
}

class FeedbackReport {
  FeedbackReport({
    required this.kind,
    required this.message,
    this.screenshotPath,
  }) : createdAt = DateTime.now();

  final FeedbackKind kind;
  final String message;

  /// Only set for bug reports (UC 45).
  final String? screenshotPath;
  final DateTime createdAt;
}
