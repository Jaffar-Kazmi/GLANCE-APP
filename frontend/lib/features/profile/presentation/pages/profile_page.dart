import 'package:glance_app/features/home/presentation/widgets/bottom_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:glance_app/app.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/services/auth_session.dart';
import 'package:glance_app/core/services/biometric_service.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/profile/presentation/pages/change_password_page.dart';
import 'package:glance_app/features/profile/presentation/pages/delete_account_page.dart';
import 'package:glance_app/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:glance_app/features/profile/presentation/pages/feedback_page.dart';
import 'package:glance_app/features/profile/presentation/pages/notification_settings_page.dart';
import 'package:glance_app/features/profile/presentation/widgets/profile_header.dart';
import 'package:glance_app/features/profile/presentation/widgets/profile_section.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';

/// Profile tab. Covers UC 16 (view), and links to UC 17, 18, 19, 20, 9, 44.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  /// UC 9: Enable / disable Biometric Fingerprint Unlock.
  Future<void> _toggleBiometric(BuildContext context, bool enable) async {
    final store = DemoStore.I;
    if (!enable) {
      store.setBiometric(false);
      AppSnackbar.show(context, 'Fingerprint unlock turned off');
      return;
    }
    final service = BiometricService();
    if (!await service.isAvailable()) {
      if (!context.mounted) return;
      AppSnackbar.show(
        context,
        'No fingerprint found on this phone. Add one in your phone Settings first.',
      );
      return;
    }
    final bool ok = await service.authenticate(
      reason: 'Scan your fingerprint to enable fingerprint unlock',
    );
    if (!context.mounted) return;
    if (ok) {
      store.setBiometric(true);
      AppSnackbar.show(context, 'Fingerprint unlock enabled');
    } else {
      // Alternative flow A.3.1: not recognized -> do not enable.
      AppSnackbar.show(context, 'Fingerprint not recognized. Unlock was not enabled.');
    }
  }

  Future<void> _logout(BuildContext context) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again to see your screenings.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    // FR-1.7: revoke the refresh token on the server, then wipe local tokens.
    await AuthSession.I.endSession(revoke: true);
    DemoStore.I.reset();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => buildLoginPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DemoStore.I,
      builder: (context, _) {
        final s = DemoStore.I;
        final int enabledAlerts = [
          s.notifications.assessmentComplete,
          s.notifications.draftReminder,
        ].where((e) => e).length;

        return Scaffold(
          body: Column(
            children: [
              ProfileHeader(
                name: s.userName,
                email: s.userEmail,
                designation: s.designation,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, GlassNavBar.clearance),
                  children: [
                    ProfileSection(
                      title: 'Professional details',
                      children: [
                        ProfileInfoRow(icon: Icons.mail_outline_rounded, label: 'Email', value: s.userEmail),
                        ProfileInfoRow(icon: Icons.phone_outlined, label: 'Phone', value: s.phone),
                        ProfileInfoRow(icon: Icons.medical_services_outlined, label: 'Designation', value: s.designation),
                        ProfileInfoRow(icon: Icons.local_hospital_outlined, label: 'Institution', value: s.institution),
                        ProfileTile(
                          icon: Icons.edit_outlined,
                          title: 'Edit profile',
                          onTap: () => _push(context, const EditProfilePage()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ProfileSection(
                      title: 'Security',
                      children: [
                        ProfileTile(
                          icon: Icons.lock_outline_rounded,
                          title: 'Change password',
                          onTap: () => _push(context, const ChangePasswordPage()),
                        ),
                        ProfileTile(
                          icon: Icons.fingerprint_rounded,
                          title: 'Fingerprint unlock',
                          subtitle: 'Unlock the app with your fingerprint on this device',
                          trailing: Switch(
                            value: s.biometricEnabled,
                            onChanged: (v) => _toggleBiometric(context, v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ProfileSection(
                      title: 'Preferences',
                      children: [
                        ProfileTile(
                          icon: Icons.notifications_none_rounded,
                          title: 'Notifications',
                          subtitle: '$enabledAlerts of 2 alerts on',
                          onTap: () => _push(context, const NotificationSettingsPage()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ProfileSection(
                      title: 'Support',
                      children: [
                        ProfileTile(
                          icon: Icons.feedback_outlined,
                          title: 'Send feedback or report a bug',
                          onTap: () => _push(context, const FeedbackPage()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ProfileSection(
                      title: 'Account',
                      children: [
                        ProfileTile(
                          icon: Icons.logout_rounded,
                          title: 'Log out',
                          color: AppColors.error,
                          onTap: () => _logout(context),
                        ),
                        ProfileTile(
                          icon: Icons.delete_outline_rounded,
                          title: 'Delete account',
                          subtitle: 'Deactivated for 30 days, then permanently deleted',
                          color: AppColors.error,
                          onTap: () => _push(context, const DeleteAccountPage()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const Center(
                      child: Text(
                        'GLANCE v1.0.0',
                        style: TextStyle(fontSize: 12, color: AppColors.textHint),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
