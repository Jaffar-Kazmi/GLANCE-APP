import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the JWT tokens in the phone's encrypted storage (NFR-3).
/// Also keeps the e-mail for "Remember me" (FR-1.5: e-mail ONLY, never a login).
class SecureStorageService {
  SecureStorageService._();
  static final SecureStorageService I = SecureStorageService._();

  static const String _accessKey = 'access_token';
  static const String _refreshKey = 'refresh_token';
  static const String _emailKey = 'remembered_email';

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, String? value) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {
      // storage unavailable: nothing else we can do
    }
  }

  Future<String?> accessToken() => _read(_accessKey);
  Future<String?> refreshToken() => _read(_refreshKey);

  Future<void> saveTokens({required String access, String? refresh}) async {
    await _write(_accessKey, access);
    if (refresh != null) await _write(_refreshKey, refresh);
  }

  Future<void> clearTokens() async {
    await _write(_accessKey, null);
    await _write(_refreshKey, null);
  }

  Future<String?> rememberedEmail() => _read(_emailKey);
  Future<void> saveRememberedEmail(String? email) => _write(_emailKey, email);
}
