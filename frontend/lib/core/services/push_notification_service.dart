import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/profile/domain/entities/notification_setting.dart';

/// Background / terminated messages (FR-1.18.3). FCM already shows the
/// notification itself (the server sends a `notification` block), so this
/// only has to exist; it must be a top-level function.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// What the app does with one push in the foreground.
enum PushAction { ignore, showInApp }

/// Firebase Cloud Messaging for "assessment completed" alerts (FR-1.18).
///
/// * App closed / in background: Android/iOS show the system notification (FR-1.18.3).
/// * App open on the Results screen: nothing is shown (FR-1.18.1).
/// * App open on any other screen: an in-app alert (FR-1.18.2).
///
/// Needs android/app/google-services.json and ios/Runner/GoogleService-Info.plist.
/// Without them Firebase fails to start, and the app simply runs without push.
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService I = PushNotificationService._();

  /// The assessment open on the Results screen right now (set by ResultsPage).
  static final ValueNotifier<String?> visibleResultsAssessmentId = ValueNotifier<String?>(null);

  /// Set by app.dart: shows an in-app alert / opens a result.
  void Function(String title, String body, String? assessmentId)? onInAppAlert;
  void Function(String assessmentId)? onOpenResult;

  bool _ready = false;
  String? _token;
  StreamSubscription<String>? _refreshSub;

  bool get isReady => _ready;

  /// Call once in main(). Never throws.
  Future<void> init() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen(_onOpened);
      // iOS: show the banner even in the foreground only if we decide to (we use in-app alerts).
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );
      _ready = true;
    } catch (e) {
      debugPrint('Push disabled: Firebase could not start ($e). Add google-services.json / GoogleService-Info.plist.');
    }
  }

  /// After login: ask permission (Android 13+ / iOS), get the FCM token and
  /// register it with POST /notifications/device-token. Never throws.
  Future<void> registerDevice({Dio? dio}) async {
    if (!_ready) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      final token = await messaging.getToken();
      if (token == null) return;
      await sendToken(token, dio: dio);

      await _refreshSub?.cancel();
      _refreshSub = messaging.onTokenRefresh.listen((t) => sendToken(t, dio: dio).catchError((Object _) {}));

      // Tapped a notification while the app was closed.
      final initial = await messaging.getInitialMessage();
      if (initial != null) _onOpened(initial);
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  /// POST /notifications/device-token.
  Future<void> sendToken(String token, {Dio? dio}) async {
    await (dio ?? DioClient.I.dio).post<dynamic>('/notifications/device-token', data: {
      'push_token': token,
      'platform': platformName(),
    });
    _token = token;
  }

  /// On logout: stop pushes to this phone (DELETE /notifications/device-token).
  /// Must run while the access token is still valid. Never throws.
  Future<void> unregisterDevice({Dio? dio}) async {
    final token = _token;
    await _refreshSub?.cancel();
    _refreshSub = null;
    _token = null;
    if (token == null) return;
    try {
      await (dio ?? DioClient.I.dio).delete<dynamic>(
        '/notifications/device-token',
        data: {'push_token': token},
        options: Options(extra: const {'retried': true}),
      );
    } catch (_) {
      // The server also drops tokens Firebase reports as unregistered.
    }
  }

  /// The backend accepts only "android" or "ios".
  static String platformName() => Platform.isIOS ? 'ios' : 'android';

  /// FR-1.18 rules for a push that arrives while the app is open.
  static PushAction decideForeground({
    required Map<String, dynamic> data,
    required NotificationSetting setting,
    required String? visibleResultsId,
  }) {
    final isCompletion = data['type'] == 'assessment_completed';
    final kind = isCompletion ? NotificationKind.assessmentComplete : NotificationKind.draftReminder;
    // On the Results screen (FR-1.18.1) nothing is shown at all.
    final channel = NotificationRules.decide(
      setting: setting,
      kind: kind,
      appInForeground: true,
      onResultsScreen: visibleResultsId != null,
    );
    return channel == NotificationChannel.inApp ? PushAction.showInApp : PushAction.ignore;
  }

  void _onForeground(RemoteMessage m) {
    final action = decideForeground(
      data: m.data,
      setting: DemoStore.I.notifications,
      visibleResultsId: visibleResultsAssessmentId.value,
    );
    if (action != PushAction.showInApp) return;
    onInAppAlert?.call(
      m.notification?.title ?? 'GLANCE',
      m.notification?.body ?? 'Screening results are ready.',
      m.data['assessment_id']?.toString(),
    );
  }

  void _onOpened(RemoteMessage m) {
    final id = m.data['assessment_id']?.toString();
    if (id != null && id.isNotEmpty) onOpenResult?.call(id);
  }
}
