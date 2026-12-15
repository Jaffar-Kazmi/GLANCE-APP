import 'package:flutter/foundation.dart';
import 'package:glance_app/features/assessment/data/datasources/remote/assessment_remote_datasource.dart';
import 'package:glance_app/features/auth/data/models/clinician_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';
import 'package:glance_app/features/profile/domain/entities/notification_setting.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum RiskLevel { low, moderate, high }

class ScreeningSession {
  ScreeningSession({
    required this.id,
    required this.name,
    required this.age,
    required this.sex,
    this.patientId,
    this.assessmentId,
    this.sessionCode,
    this.surface,
  }) : createdAt = DateTime.now();

  /// The ONE surface this screening is for (per-surface flow: Eye, Oral or
  /// Nail each have their own screening). Null = old multi-surface session.
  final BodySurface? surface;

  /// Surfaces this session must capture.
  List<BodySurface> get targetSurfaces => surface == null ? BodySurface.active : [surface!];

  /// Patient code from the server (e.g. A7K9P2).
  final String id;

  /// Server ids (null only for old local demo sessions).
  final String? patientId;
  final String? assessmentId;
  final String? sessionCode; // e.g. PAT-20261119-001

  /// Surfaces whose photo is already stored on the server.
  final Set<BodySurface> uploaded = {};

  final String name;
  final int age;
  final String sex;
  final DateTime createdAt;

  /// Captured image path per surface.
  final Map<BodySurface, String> images = {};

  int get capturedCount => images.length;
  /// Complete = every surface that is ACTIVE in this release has a photo
  /// (Phase 2 surfaces cannot be captured, so they never count as missing).
  bool get isComplete => targetSurfaces.every(images.containsKey);

  /// Active surfaces still without a photo (for the FR-1.28 prompt).
  List<BodySurface> get missingSurfaces =>
      targetSurfaces.where((s) => !images.containsKey(s)).toList();
}

/// In-memory state for the signed-in clinician. Profile, notification
/// preferences and account status mirror the server (GET/PATCH /me); this is
/// only the cache the screens listen to. Screening RESULTS and HISTORY
/// are no longer kept here: they come from the API (see HistoryStore and
/// ResultRemoteDataSource).
class DemoStore extends ChangeNotifier {
  DemoStore._();
  static final DemoStore I = DemoStore._();

  String userName = '';
  String userEmail = '';

  // ---- Profile (UC 16-21, 9, 44, 45) ----
  String phone = '';
  String designation = 'Clinician';
  String institution = '';

  /// False for Google-only accounts (no password to change / confirm).
  bool hasPassword = true;
  bool biometricEnabled = false;
  NotificationSetting notifications = const NotificationSetting();
  DateTime? deletionRequestedAt;
  final List<FeedbackReport> feedbackReports = [];

  /// Same as notifications.assessmentComplete (server field push_enabled).
  bool get pushEnabled => notifications.assessmentComplete;

  /// Copies GET /me or PATCH /me into the screens' state.
  void applyServerProfile(ClinicianModel me) {
    userName = me.fullName;
    userEmail = me.email;
    phone = me.phone;
    designation = me.designation.isEmpty ? 'Clinician' : me.designation;
    institution = me.institution;
    hasPassword = me.hasPassword;
    notifications = NotificationSetting(
      assessmentComplete: me.pushEnabled,
      draftReminder: me.draftRemindersEnabled,
    );
    notifyListeners();
  }

  /// UC 9: local only. Nothing biometric is ever sent to a server.
  void setBiometric(bool value) {
    biometricEnabled = value;
    notifyListeners();
    // Only the on/off flag is saved, never the fingerprint.
    SharedPreferences.getInstance()
        .then<void>((p) async => p.setBool(_biometricKey, value))
        .catchError((Object _) {});
  }

  static const String _biometricKey = 'biometric_enabled';

  /// Call once in main() so the switch survives an app restart.
  Future<void> loadSavedPreferences() async {
    try {
      final p = await SharedPreferences.getInstance();
      biometricEnabled = p.getBool(_biometricKey) ?? false;
      notifyListeners();
    } catch (_) {
      // storage not available: keep the default (off)
    }
  }

  /// UC 19 (local cache; the page saves it with PATCH /me first)
  void setNotifications(NotificationSetting value) {
    notifications = value;
    notifyListeners();
  }

  /// UC 20/21: account is deactivated for 30 days, data is kept until then.
  void requestAccountDeletion() {
    deletionRequestedAt = DateTime.now();
    notifyListeners();
  }

  DateTime? get deletionDate =>
      deletionRequestedAt?.add(const Duration(days: 30));

  /// UC 21 alt flow: logging in within 30 days cancels the deletion.
  bool cancelPendingDeletion() {
    if (deletionRequestedAt == null) return false;
    deletionRequestedAt = null;
    notifyListeners();
    return true;
  }

  /// UC 44/45: keeps a copy of what was sent (shown nowhere else).
  void addFeedback(FeedbackReport report) {
    feedbackReports.insert(0, report);
    notifyListeners();
  }

  final List<ScreeningSession> drafts = [];
  int _counter = 0;

  /// Shows the upcoming ID without using it (form can open/close freely).
  String peekNextPatientId() => 'PAT-${1001 + _counter}';

  /// Consumes the ID. Call only when a screening session is actually created.
  String nextPatientId() => 'PAT-${1001 + _counter++}';

  void saveDraft(ScreeningSession s) {
    if (!drafts.contains(s)) drafts.insert(0, s);
    notifyListeners();
  }

  void deleteDraft(ScreeningSession s) {
    drafts.remove(s);
    notifyListeners();
    // FR-1.44: a draft is permanently deleted on the server too.
    final id = s.assessmentId;
    if (id != null) {
      AssessmentRemoteDataSource().delete(id).catchError((Object _) {});
    }
  }

  /// Analysis finished on the server: the draft is no longer a draft.
  /// Local only. It must NOT delete the assessment on the server.
  void finishDraft(ScreeningSession s) {
    if (drafts.remove(s)) notifyListeners();
  }

  void reset() {
    drafts.clear();
    HistoryStore.I.clear();
    notifyListeners();
  }
}
