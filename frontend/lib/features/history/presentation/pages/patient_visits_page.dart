import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/history/data/history_export.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/presentation/widgets/export_list_sheet.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/risk_badge.dart';

/// One patient's history across visits: every finished screening for this
/// patient code, newest first, with the risk trend and a PDF export.
class PatientVisitsPage extends StatefulWidget {
  const PatientVisitsPage({
    super.key,
    required this.patientCode,
    required this.patientName,
    this.source,
    this.exporter,
  });

  final String patientCode;
  final String patientName;

  /// Only for tests.
  final HistoryRemoteDataSource? source;
  final HistoryExporter? exporter;

  /// Keeps only this patient's rows (the server search also matches names
  /// and session codes), newest first.
  static List<AssessmentSummaryModel> visitsOf(String patientCode, List<AssessmentSummaryModel> rows) {
    final code = patientCode.toUpperCase();
    return rows.where((r) => r.patientCode.toUpperCase() == code).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  State<PatientVisitsPage> createState() => _PatientVisitsPageState();
}

class _PatientVisitsPageState extends State<PatientVisitsPage> {
  late final HistoryRemoteDataSource _source = widget.source ?? HistoryStore.I.source;
  List<AssessmentSummaryModel>? _visits;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _source.list(search: widget.patientCode);
      if (!mounted) return;
      setState(() => _visits = PatientVisitsPage.visitsOf(widget.patientCode, rows));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load this patient\'s visits.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(AssessmentSummaryModel r) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ResultsPage(assessmentId: r.assessmentId, readOnly: true)))
        .then((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final visits = _visits;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient history'),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            key: const ValueKey('patient-visits-export'),
            tooltip: 'Export PDF',
            onPressed: visits == null
                ? null
                : () => showExportListSheet(
                      context,
                      rows: visits,
                      title: 'Patient history: ${widget.patientName} (${widget.patientCode})',
                      patientCode: widget.patientCode,
                      exporter: widget.exporter,
                    ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(widget.patientName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            Text('Patient ID ${widget.patientCode}', style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            if (visits == null && _loading)
              const Padding(
                padding: EdgeInsets.only(top: 80),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (visits == null)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Column(children: [
                  Text(_error ?? 'Could not load this patient\'s visits.',
                      textAlign: TextAlign.center, style: const TextStyle(color: AppColors.error)),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _load, child: const Text('Retry')),
                ]),
              )
            else if (visits.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(
                  child: Text('No finished screenings for this patient yet.',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
              )
            else ...[
              Text('${visits.length} visit${visits.length == 1 ? '' : 's'}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (var i = 0; i < visits.length; i++)
                Card(
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  child: ListTile(
                    key: ValueKey('visit-${visits[i].assessmentId}'),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.mist,
                      child: Text('${visits.length - i}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    title: Text(
                      '${visits[i].createdAt.day}/${visits[i].createdAt.month}/${visits[i].createdAt.year}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('${visits[i].sessionCode} · ${HistoryExporter.verdictText(visits[i].verdictStatus)}'),
                    trailing: visits[i].risk == null ? null : RiskBadge(level: visits[i].risk!),
                    onTap: () => _open(visits[i]),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
