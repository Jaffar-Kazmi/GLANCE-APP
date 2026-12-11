/// Backend address. Change ONE of these (see the comment on [baseUrl]).
class AppConfig {
  AppConfig._();

  /// Pick the address that matches how you run the app:
  ///   * Android emulator ......... http://10.0.2.2:8000/v1
  ///   * Real phone (same Wi-Fi) .. http://<HOST-LAPTOP-IP>:8000/v1
  ///       (backend laptop: Ubuntu `hostname -I`, Windows `ipconfig`)
  ///
  /// Either edit [defaultValue] below, or pass it without touching code:
  ///   flutter run --dart-define=API_BASE_URL=http://192.168.1.50:8000/v1
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
      defaultValue: 'https://prizes-bands-packet-essence.trycloudflare.com/v1', // <-- CHANGE ME
  );
}
