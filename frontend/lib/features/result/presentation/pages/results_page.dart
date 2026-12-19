import 'package:flutter/material.dart';
import 'package:glance_app/core/services/push_notification_service.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/history/presentation/pages/patient_visits_page.dart';
import 'package:glance_app/features/history/presentation/widgets/export_button.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/widgets/heatmap_viewer.dart';
import 'package:glance_app/features/result/presentation/widgets/verdict_selector.dart';
import 'package:glance_app/shared/widgets/disclaimer_banner.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Decrypted AI screening result: overall risk, per-condition scores,
/// Grad-CAM heatmaps and the clinician verdict.
///
/// Data comes from GET /v1/assessments/{id}.
///  * Right after analysis: pass [initial] (already fetched) and [session]
///    (so the heatmap can be drawn over the photo that is on this phone).
///  * From History: pass only [assessmentId] and [readOnly] = true.
class ResultsPage extends StatefulWidget {
  const ResultsPage({
    super.key,
    required this.assessmentId,
    this.session,
    this.initial,
    this.readOnly = false,
    this.api,
  });

  final String assessmentId;
  final ScreeningSession? session;
  final AssessmentDetailModel? initial;
  final bool readOnly;

  /// Only for tests: a fake API.
  final ResultRemoteDataSource? api;

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  @override
  void dispose() {
    if (PushNotificationService.visibleResultsAssessmentId.value == widget.assessmentId) {
      PushNotificationService.visibleResultsAssessmentId.value = null;
    }
    super.dispose();
  }

  late final ResultRemoteDataSource _api = widget.api ?? ResultRemoteDataSource();

  AssessmentDetailModel? _detail;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // FR-1.18.1: no notification while the clinician is on the Results screen.
    PushNotificationService.visibleResultsAssessmentId.value = widget.assessmentId;
    _detail = widget.initial;
    if (_detail == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await _api.getDetail(widget.assessmentId);
      if (!mounted) return;
      setState(() => _detail = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load this result.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _close() {
    HistoryStore.I.refresh();
    if (widget.readOnly) {
      Navigator.pop(context);
    } else {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Results'), backgroundColor: Colors.transparent),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    final d = _detail;
    if (d == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'No result to show.', textAlign: TextAlign.center),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final ai = d.aiResult;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _HeaderCard(detail: d),
        if (d.patientCode.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('results-patient-visits'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PatientVisitsPage(patientCode: d.patientCode, patientName: d.patientName),
                ),
              ),
              icon: const Icon(Icons.history_rounded),
              label: const Text('All visits of this patient'),
            ),
          ),
        const SizedBox(height: 12),
        if (ai == null)
          const Text('The AI result is not available for this screening yet.',
              style: TextStyle(color: AppColors.textSecondary))
        else ...[
          // Two models (disease + anemia), combined: a disease beats "healthy",
          // two different findings both show, two "healthy" show once.
          if (ai.findings.isNotEmpty) ...[
            Text(ai.findings.length > 1 ? 'Predicted conditions' : 'Predicted condition',
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (final f in ai.findings) _FindingTile(key: ValueKey('finding-${f.label}'), finding: f),
          ] else if (ai.topPrediction != null) ...[
            const Text('Predicted condition', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            _ConditionTile(prediction: ai.topPrediction!),
          ],
          if (ai.heatmaps.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Grad-CAM heatmaps', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Highlighted areas influenced the AI result the most.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            for (final h in ai.heatmaps)
              HeatmapViewer(
                key: ValueKey(h.heatmapId),
                heatmap: h,
                api: _api,
                localImagePath: h.surface == null ? null : widget.session?.images[h.surface],
                fallbackUncertainty: ai.uncertainty,
              ),
          ],
          const SizedBox(height: 8),
          VerdictPanel(
            assessmentId: d.assessmentId,
            api: _api,
            initial: d.verdict,
            onSaved: (_) => HistoryStore.I.refresh(),
          ),
        ],
        const SizedBox(height: 16),
        const DisclaimerBanner(),
        const SizedBox(height: 18),
        // FR-1.42: export the full screening summary as a PDF.
        if (ai != null) ...[
          ExportReportButton(detail: d, session: widget.session),
          const SizedBox(height: 10),
        ],
        PrimaryButton(label: widget.readOnly ? 'Back' : 'Done', onPressed: _close),
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.detail});
  final AssessmentDetailModel detail;

  @override
  Widget build(BuildContext context) {
    final ai = detail.aiResult;
    // No result yet / unknown level: show a neutral card, never "Low risk".
    final risk = ai?.risk;
    if (risk == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.mist,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${detail.patientName} · ${detail.patientCode}',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 8),
            const Text('Result pending', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: risk.color.withAlpha(22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: risk.color.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${detail.patientName} · ${detail.patientCode} · ${detail.patientAge}y ${detail.patientSex}',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          if (detail.sessionCode.isNotEmpty)
            Text(detail.sessionCode, style: const TextStyle(color: AppColors.textHint, fontSize: 11.5)),
          const SizedBox(height: 8),
          Text(risk.label, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: risk.color)),
          const SizedBox(height: 6),
          const Text('Recommended clinical action',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(risk.recommendation,
              key: const ValueKey('clinical-action'),
              style: const TextStyle(height: 1.4, color: AppColors.textPrimary)),
          if (ai != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (ai.needsReferral)
                  _Chip(text: 'Referral recommended', color: AppColors.riskHigh),
                _Chip(text: 'Uncertainty ${(ai.uncertainty * 100).round()}%', color: AppColors.primary),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withAlpha(28), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

class _ConditionTile extends StatelessWidget {
  const _ConditionTile({required this.prediction});
  final ConditionPredictionModel prediction;

  Color get _color => prediction.riskScore >= 0.66
      ? AppColors.riskHigh
      : prediction.riskScore >= 0.33
          ? AppColors.riskModerate
          : AppColors.riskLow;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(prediction.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${(prediction.riskScore * 100).round()}%',
                style: TextStyle(fontWeight: FontWeight.w800, color: _color)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: prediction.riskScore.clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              backgroundColor: AppColors.border,
              color: _color,
            ),
          ),
          const SizedBox(height: 6),
          Text('Model confidence ${(prediction.confidence * 100).round()}%',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _FindingTile extends StatelessWidget {
  const _FindingTile({super.key, required this.finding});
  final FindingModel finding;

  @override
  Widget build(BuildContext context) {
    final color = finding.isHealthy ? AppColors.riskLow : AppColors.riskModerate;
    final c = finding.confidence;
    final String? detail = finding.source == 'anemia'
        ? (finding.anemiaWord == null ? null : 'Anemia ${finding.anemiaWord!.toLowerCase()}')
        : (c == null ? null : 'Model confidence ${(c * 100).round()}%');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withAlpha(140)),
      ),
      child: Row(
        children: [
          Icon(finding.isHealthy ? Icons.check_circle_rounded : Icons.warning_amber_rounded, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(finding.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
