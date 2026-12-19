import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/shared/widgets/disclaimer_banner.dart';

/// The limits a clinician must see (model guide, section 9). Opened from the
/// info icon and the "Limits of these results" link on the Results screen.
class ModelLimitsPage extends StatelessWidget {
  const ModelLimitsPage({super.key});

  static const String title = 'About these results';

  static const List<(String, String)> limits = [
    (
      'A tool to support you, not a diagnosis',
      'GLANCE is a decision-support tool. It does not give a diagnosis. The clinician decides.',
    ),
    (
      'The anemia percentage is a rough guide',
      'The percentage next to Unlikely, Possible or Likely is a rough guide. It is not an exact chance.',
    ),
    (
      'The anemia models can call healthy people anemic',
      'They often call healthy people anemic. In one nail dataset, only 39% of normal women were called normal. '
          'The eye anemia model was trained on one dataset only.',
    ),
    (
      'No pregnancy or age specific cut-off',
      'The anemia models do not use a hemoglobin cut-off that is specific to pregnancy or to age.',
    ),
    (
      'Heatmaps show where the model looked, not why',
      'Heatmaps were not checked by a doctor.',
    ),
    (
      'Eye: uveitis is often missed',
      'The eye model often misses uveitis.',
    ),
    (
      'Oral: few cancer photos to test on',
      'There were few cancer photos to test the oral model on.',
    ),
    (
      'No photo quality check in the analysis',
      'The analysis does not check photo quality, so a blurry photo still gets a result. Please retake photos that are unclear.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(title), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: ListView(
          key: const ValueKey('model-limits-list'),
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Please read these limits before you rely on a result.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 14),
            for (final item in limits)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.$1, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 4),
                    Text(item.$2, style: const TextStyle(color: AppColors.textSecondary, height: 1.4)),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            const DisclaimerBanner(),
          ],
        ),
      ),
    );
  }
}
