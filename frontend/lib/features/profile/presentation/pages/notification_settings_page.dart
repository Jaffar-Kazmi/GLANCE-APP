import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/profile/presentation/widgets/profile_section.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';

/// UC 19: toggle assessment completion alerts and draft session reminders.
class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DemoStore.I,
      builder: (context, _) {
        final s = DemoStore.I;
        void save(bool? assessment, bool? draft) {
          s.setNotifications(
            s.notifications.copyWith(assessmentComplete: assessment, draftReminder: draft),
          );
          AppSnackbar.show(context, 'Notification preferences saved');
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Notifications'), backgroundColor: Colors.transparent),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ProfileSection(
                  title: 'Alerts',
                  children: [
                    ProfileTile(
                      icon: Icons.fact_check_outlined,
                      title: 'Assessment completion',
                      subtitle: 'Tell me when an analysis is finished',
                      trailing: Switch(
                        value: s.notifications.assessmentComplete,
                        onChanged: (v) => save(v, null),
                      ),
                    ),
                    ProfileTile(
                      icon: Icons.edit_note_rounded,
                      title: 'Draft reminders',
                      subtitle: 'Remind me about unfinished screening drafts',
                      trailing: Switch(
                        value: s.notifications.draftReminder,
                        onChanged: (v) => save(null, v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    'HOW ALERTS ARE SHOWN',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    children: [
                      _RuleRow(
                        icon: Icons.visibility_off_outlined,
                        title: 'On the Results screen',
                        text: 'No alert, you are already looking at the result.',
                      ),
                      SizedBox(height: 14),
                      _RuleRow(
                        icon: Icons.notifications_active_outlined,
                        title: 'On any other screen',
                        text: 'An in-app alert appears.',
                      ),
                      SizedBox(height: 14),
                      _RuleRow(
                        icon: Icons.phonelink_ring_outlined,
                        title: 'App closed or in background',
                        text: 'A push notification is sent to your phone.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: AppColors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 2),
              Text(
                text,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
