import 'package:flutter/material.dart';
import 'package:glance_app/app.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/services/auth_session.dart';
import 'package:glance_app/core/services/push_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DemoStore.I.loadSavedPreferences(); // fingerprint on/off
  await AuthSession.I.load(); // remembered e-mail (Remember me)
  await PushNotificationService.I.init(); // FCM (FR-1.18.3); no-op without Firebase config
  runApp(const GlanceApp());
}
