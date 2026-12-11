/// Google Sign-In configuration. NO secrets live in the code: pass the
/// client IDs at build time, e.g.
///
///   flutter run \
///     --dart-define=GOOGLE_SERVER_CLIENT_ID=1234-abc.apps.googleusercontent.com \
///     --dart-define=GOOGLE_IOS_CLIENT_ID=1234-ios.apps.googleusercontent.com
///
/// * GOOGLE_SERVER_CLIENT_ID = the **Web application** OAuth client ID from
///   Google Cloud Console. Android REQUIRES it to return an ID token, and the
///   backend must list the same value in GOOGLE_CLIENT_IDS (audience check).
/// * GOOGLE_IOS_CLIENT_ID = the iOS OAuth client ID (only for iPhone builds).
/// * The Android OAuth client needs package `com.glance.glance_app` + the
///   SHA-1 of the signing key (`cd android && ./gradlew signingReport`).
class GoogleConfig {
  GoogleConfig._();

  static const String serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '982291798560-lubvmfooj4uc5c1jv9ud9f2mil1jch3s.apps.googleusercontent.com',
  );
  static const String iosClientId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  static bool get isConfigured => serverClientId.isNotEmpty;
}
