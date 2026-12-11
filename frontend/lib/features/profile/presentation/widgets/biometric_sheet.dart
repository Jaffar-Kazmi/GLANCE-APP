import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Returns true when the fingerprint is recognized on the device.
typedef BiometricAuthenticator = Future<bool> Function();

/// TEMPORARY: always succeeds after a short scan.
/// TODO: replace with local_auth -> LocalAuthentication().authenticate(...)
/// (uncomment `local_auth` in pubspec.yaml). The check stays on the device,
/// no biometric data is sent to the server (FR-1.8.1).
Future<bool> demoAuthenticate() async {
  await Future<void>.delayed(const Duration(milliseconds: 900));
  return true;
}

/// UC 9: bottom sheet asking the clinician to scan a fingerprint.
/// Pops true = recognized, false = not recognized (gave up), null = cancelled.
class BiometricSheet extends StatefulWidget {
  const BiometricSheet({super.key, this.authenticate = demoAuthenticate});

  final BiometricAuthenticator authenticate;

  @override
  State<BiometricSheet> createState() => _BiometricSheetState();
}

enum _ScanState { idle, scanning, failed }

class _BiometricSheetState extends State<BiometricSheet> {
  _ScanState _state = _ScanState.idle;

  Future<void> _scan() async {
    setState(() => _state = _ScanState.scanning);
    bool ok = false;
    try {
      ok = await widget.authenticate();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _state = _ScanState.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool failed = _state == _ScanState.failed;
    final bool scanning = _state == _ScanState.scanning;
    final Color tint = failed ? AppColors.error : AppColors.primary;

    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        24 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Enable fingerprint unlock',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Your fingerprint is checked on this device only. Nothing biometric is sent to our servers.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 26),
          GestureDetector(
            onTap: scanning ? null : _scan,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tint.withAlpha(22),
                border: Border.all(color: tint.withAlpha(90), width: 2),
              ),
              child: scanning
                  ? Padding(
                      padding: const EdgeInsets.all(30),
                      child: CircularProgressIndicator(strokeWidth: 3, color: tint),
                    )
                  : Icon(Icons.fingerprint_rounded, size: 54, color: tint),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            failed
                ? 'Fingerprint not recognized'
                : scanning
                    ? 'Scanning...'
                    : 'Tap the sensor to scan',
            style: TextStyle(fontWeight: FontWeight.w700, color: tint),
          ),
          const SizedBox(height: 24),
          if (failed) ...[
            PrimaryButton(label: 'Try again', onPressed: _scan),
            const SizedBox(height: 6),
          ],
          TextButton(
            onPressed: scanning
                ? null
                : () => Navigator.of(context).pop(failed ? false : null),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
