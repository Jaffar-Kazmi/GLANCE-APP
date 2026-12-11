// FR-1.18 display rules + device-token registration for FCM (FR-1.18.3).
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/services/push_notification_service.dart';
import 'package:glance_app/features/profile/domain/entities/notification_setting.dart';

import '../helpers/fake_dio.dart';

const _done = {'type': 'assessment_completed', 'assessment_id': 'a1'};

void main() {
  group('foreground push rules', () {
    test('FR-1.18.1: on the Results screen nothing is shown', () {
      expect(
        PushNotificationService.decideForeground(
            data: _done, setting: const NotificationSetting(), visibleResultsId: 'a1'),
        PushAction.ignore,
      );
    });

    test('FR-1.18.2: on any other screen an in-app alert is shown', () {
      expect(
        PushNotificationService.decideForeground(
            data: _done, setting: const NotificationSetting(), visibleResultsId: null),
        PushAction.showInApp,
      );
    });

    test('completion alerts switched off -> nothing', () {
      expect(
        PushNotificationService.decideForeground(
            data: _done,
            setting: const NotificationSetting(assessmentComplete: false),
            visibleResultsId: null),
        PushAction.ignore,
      );
    });

    test('other pushes follow the draft-reminder toggle', () {
      const other = {'type': 'draft_reminder'};
      expect(
        PushNotificationService.decideForeground(
            data: other, setting: const NotificationSetting(draftReminder: false), visibleResultsId: null),
        PushAction.ignore,
      );
      expect(
        PushNotificationService.decideForeground(
            data: other, setting: const NotificationSetting(), visibleResultsId: null),
        PushAction.showInApp,
      );
    });
  });

  group('device token', () {
    test('token is registered with POST /notifications/device-token', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 200, body: {}), capture: a);
      await PushNotificationService.I.sendToken('fcm-token-1234567890', dio: dio);
      final c = a.single.calls.single;
      expect(c.options.method, 'POST');
      expect(c.options.path, '/notifications/device-token');
      expect(c.body, {'push_token': 'fcm-token-1234567890', 'platform': 'android'});
    });

    test('logout removes the same token, and only once', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 204, body: null), capture: a);
      await PushNotificationService.I.sendToken('fcm-token-1234567890', dio: dio);
      await PushNotificationService.I.unregisterDevice(dio: dio);
      await PushNotificationService.I.unregisterDevice(dio: dio);
      final calls = a.single.calls;
      expect(calls, hasLength(2));
      expect(calls[1].options.method, 'DELETE');
      expect(calls[1].body, {'push_token': 'fcm-token-1234567890'});
    });

    test('a server error during logout is swallowed', () async {
      final dio = fakeDio((o) => (status: 500, body: {'detail': 'x'}));
      await PushNotificationService.I.sendToken('t', dio: fakeDio((o) => (status: 200, body: {})));
      await PushNotificationService.I.unregisterDevice(dio: dio); // no throw
    });
  });

  test('registerDevice does nothing when Firebase is not configured', () async {
    expect(PushNotificationService.I.isReady, isFalse);
    await PushNotificationService.I.registerDevice(); // no throw, no call
  });
}
