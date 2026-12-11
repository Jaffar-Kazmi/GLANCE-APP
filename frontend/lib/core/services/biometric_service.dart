import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Fingerprint check done by the phone itself (UC 5, UC 9).
/// The fingerprint never leaves the device. We only get true / false.
class BiometricService {
  BiometricService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  /// True when the phone has a sensor AND at least one fingerprint is enrolled.
  Future<bool> isAvailable() async {
    try {
      final bool supported = await _auth.isDeviceSupported();
      final bool canCheck = await _auth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final List<BiometricType> types = await _auth.getAvailableBiometrics();
      return types.isNotEmpty;
    } on PlatformException {
      return false;
    }
  }

  /// Shows the system fingerprint prompt. Returns true only if it matched.
  Future<bool> authenticate({required String reason}) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true, // fingerprint only, no phone PIN
          stickyAuth: true,    // keeps the prompt if the app goes to background
        ),
      );
    } on PlatformException {
      // not enrolled, locked out after too many tries, etc.
      return false;
    }
  }
}
