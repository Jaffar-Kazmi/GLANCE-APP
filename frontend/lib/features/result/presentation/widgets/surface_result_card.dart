import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/widgets/heatmap_viewer.dart';
import 'package:glance_app/shared/widgets/risk_badge.dart';

/// The result of ONE photo (one result block): the surface, its risk level,
/// the short result, the disease model, the anemia model (nail and eye) and
/// the heatmaps.
///
/// Rules from the model guide that this card follows:
///  * the anemia chance is a percentage with a word, and it is a rough guide;
///  * no Hb number is ever shown (the app never receives one);
///  * every heatmap says "Shows where the model looked, not why".
class SurfaceResultCard extends StatelessWidget {
  const SurfaceResultCard({
    super.key,
    required this.result,
    required this.api,
    this.localImagePath,
  });

  final SurfaceResultModel result;
  final ResultRemoteDataSource api;

  /// The photo taken in this session (null when opened later from History).
  final String? localImagePath;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final risk = r.risk;
    final disease = r.disease;
    final anemia = r.anemia;

    return Container(
      key: ValueKey('surface-card-${r.surface}'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(r.surfaceLabel, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
              ),
              if (risk != null) RiskBadge(level: risk),
            ],
          ),
          if (r.resultText.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Result',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
            Text(
              r.resultText,
              key: ValueKey('result-text-${r.surface}'),
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: risk?.color ?? AppColors.textPrimary),
            ),
          ],
          if (!r.qualityOk && (r.qualityMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.riskModerate),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(r.qualityMessage!, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                ),
              ],
            ),
          ],
          if (disease != null) ...[
            const SizedBox(height: 12),
            _PartBox(
              key: ValueKey('disease-part-${r.surface}'),
              title: 'Disease model',
              headline: disease.displayLabel,
              figure: 'Confidence ${_pct(disease.confidence)}%',
              value: disease.confidence,
              color: AppColors.primary,
              footer: 'Uncertainty ${_pct(disease.uncertainty)}%',
            ),
          ],
          if (anemia != null) ...[
            const SizedBox(height: 10),
            _PartBox(
              key: ValueKey('anemia-part-${r.surface}'),
              title: 'Anemia model',
              headline: anemia.isAnemic ? 'Anemic' : 'Normal',
              figure: '${anemia.word} · ${anemia.percent}%',
              value: anemia.pAnemic,
              color: anemia.isAnemic ? AppColors.riskModerate : AppColors.riskLow,
              footer: 'Chance of anemia is a rough guide, not an exact chance. Uncertainty ${_pct(anemia.uncertainty)}%',
            ),
          ],
          for (final h in r.heatmaps) ...[
            const SizedBox(height: 12),
            HeatmapViewer(
              key: ValueKey(h.heatmapId),
              heatmap: h,
              api: api,
              localImagePath: localImagePath,
            ),
          ],
        ],
      ),
    );
  }

  static int _pct(double v) => (v.clamp(0.0, 1.0) * 100).round();
}

/// One model's answer: a title, a headline, a figure and a bar.
class _PartBox extends StatelessWidget {
  const _PartBox({
    super.key,
    required this.title,
    required this.headline,
    required this.figure,
    required this.value,
    required this.color,
    required this.footer,
  });

  final String title;
  final String headline;
  final String figure;
  final double value; // 0..1
  final Color color;
  final String footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.mist,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text(headline, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              Text(figure, style: TextStyle(fontWeight: FontWeight.w800, color: color)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              backgroundColor: AppColors.border,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(footer, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.3)),
        ],
      ),
    );
  }
}
