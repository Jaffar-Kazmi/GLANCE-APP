/// UC 19: notification preferences + the three display rules (FR-1.18).
enum NotificationKind { assessmentComplete, draftReminder }

enum NotificationChannel {
  /// Clinician is on the Results screen: show nothing (FR-1.18.1).
  none,

  /// App is open on any other screen: in-app alert (FR-1.18.2).
  inApp,

  /// App is closed or in the background: push via Firebase (FR-1.18.3).
  push,
}

class NotificationSetting {
  const NotificationSetting({
    this.assessmentComplete = true,
    this.draftReminder = true,
  });

  final bool assessmentComplete;
  final bool draftReminder;

  NotificationSetting copyWith({bool? assessmentComplete, bool? draftReminder}) {
    return NotificationSetting(
      assessmentComplete: assessmentComplete ?? this.assessmentComplete,
      draftReminder: draftReminder ?? this.draftReminder,
    );
  }

  bool isEnabled(NotificationKind kind) => switch (kind) {
        NotificationKind.assessmentComplete => assessmentComplete,
        NotificationKind.draftReminder => draftReminder,
      };
}

class NotificationRules {
  NotificationRules._();

  /// Call this when a notification is about to be shown.
  static NotificationChannel channelFor({
    required bool appInForeground,
    required bool onResultsScreen,
  }) {
    if (!appInForeground) return NotificationChannel.push;
    if (onResultsScreen) return NotificationChannel.none;
    return NotificationChannel.inApp;
  }

  /// Full decision: honours the clinician's toggles first, then the rules.
  static NotificationChannel decide({
    required NotificationSetting setting,
    required NotificationKind kind,
    required bool appInForeground,
    required bool onResultsScreen,
  }) {
    if (!setting.isEnabled(kind)) return NotificationChannel.none;
    return channelFor(
      appInForeground: appInForeground,
      onResultsScreen: onResultsScreen,
    );
  }
}
