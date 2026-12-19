import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/domain/usecases/filter_history.dart';
import 'package:glance_app/features/history/presentation/pages/patient_visits_page.dart';
import 'package:glance_app/features/history/presentation/widgets/export_list_sheet.dart';
import 'package:glance_app/features/history/presentation/widgets/filter_bottom_sheet.dart';
import 'package:glance_app/features/home/presentation/widgets/bottom_nav_bar.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart' show conditionLabel;
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/risk_badge.dart';

/// History tab: GET /v1/assessments?search=  (newest first).
/// Search matches session code (PAT-20261121-001), 6-character patient code
/// or patient name. Long-press a row to hide it (DELETE /v1/assessments/{id}).
/// The PDF button exports the rows on screen (search + filter applied); the
/// person icon opens that patient's history across visits.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _search = TextEditingController();
  Timer? _debounce;

  String _query = '';
  List<AssessmentSummaryModel>? _results; // only while a search is active
  bool _searching = false;
  String? _searchError;

  /// FR-1.40: date range, patient ID, condition, risk (on top of the search).
  HistoryFilter _filter = const HistoryFilter();

  Future<void> _openFilter() async {
    final f = await showHistoryFilterSheet(context, _filter);
    if (f != null && mounted) setState(() => _filter = f);
  }

  HistoryStore get _store => HistoryStore.I;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _store.refresh());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    setState(() {}); // shows / hides the clear (x) button
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _runSearch(text));
  }

  Future<void> _runSearch(String text) async {
    final q = text.trim();
    if (q.isEmpty) {
      setState(() {
        _query = '';
        _results = null;
        _searching = false;
        _searchError = null;
      });
      return;
    }
    setState(() {
      _query = q;
      _searching = true;
      _searchError = null;
    });
    try {
      final rows = await _store.source.list(search: q);
      if (!mounted || _query != q) return; // a newer search replaced this one
      setState(() => _results = rows);
    } on ApiException catch (e) {
      if (mounted && _query == q) setState(() => _searchError = e.message);
    } catch (_) {
      if (mounted && _query == q) setState(() => _searchError = 'Search failed. Please try again.');
    } finally {
      if (mounted && _query == q) setState(() => _searching = false);
    }
  }

  Future<void> _refresh() async {
    await _store.refresh();
    if (_query.isNotEmpty) await _runSearch(_query);
  }

  Future<void> _hide(AssessmentSummaryModel r) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hide this screening?'),
        content: Text('${r.patientName} · ${r.sessionCode} will be removed from your history. The clinical audit record is kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hide', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await _store.source.hide(r.assessmentId);
      if (!mounted) return;
      await _refresh();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// The rows currently on screen (search + filter).
  List<AssessmentSummaryModel> get _visibleRows =>
      _filter.apply(_query.isNotEmpty ? (_results ?? const <AssessmentSummaryModel>[]) : _store.items);

  String get _exportSubtitle {
    final parts = <String>[];
    if (_query.isNotEmpty) parts.add('Search: "$_query"');
    final range = _filter.range;
    if (range != null) {
      String f(DateTime d) => '${d.day}/${d.month}/${d.year}';
      parts.add('Dates: ${f(range.start)} - ${f(range.end)}');
    }
    if (_filter.patientId.trim().isNotEmpty) parts.add('Patient ID: ${_filter.patientId.trim().toUpperCase()}');
    if (_filter.conditions.isNotEmpty) {
      parts.add('Condition: ${_filter.conditions.map(conditionLabel).join(', ')}');
    }
    if (_filter.risks.isNotEmpty) {
      parts.add('Risk: ${_filter.risks.map((r) => r.name[0].toUpperCase() + r.name.substring(1)).join(', ')}');
    }
    return parts.isEmpty ? 'All screenings' : parts.join(' · ');
  }

  void _export() => showExportListSheet(
        context,
        rows: _visibleRows,
        title: 'Screening history',
        subtitle: _exportSubtitle,
      );

  void _openPatient(AssessmentSummaryModel r) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PatientVisitsPage(patientCode: r.patientCode, patientName: r.patientName),
      ),
    );
  }

  void _open(AssessmentSummaryModel r) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ResultsPage(assessmentId: r.assessmentId, readOnly: true)),
    ).then((_) {
      // the clinician may have saved a verdict inside
      if (mounted) _refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            key: const ValueKey('history-export'),
            tooltip: 'Export PDF',
            onPressed: _export,
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            key: const ValueKey('history-filter'),
            tooltip: 'Filter',
            onPressed: _openFilter,
            icon: Badge(
              isLabelVisible: _filter.isActive,
              smallSize: 8,
              child: const Icon(Icons.filter_list_rounded),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              controller: _search,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search name, patient code or session code',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          _runSearch('');
                        },
                      ),
                filled: true,
                fillColor: AppColors.fieldFill,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _store,
              builder: (context, _) {
                final searching = _query.isNotEmpty;
                final items = _visibleRows;
                final busy = searching ? _searching : _store.loading;
                final error = searching ? _searchError : _store.error;

                if (items.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: busy
                              ? const CircularProgressIndicator()
                              : Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 32),
                                  child: Text(
                                    error ?? (searching || _filter.isActive ? 'No matching screenings' : 'No screenings yet'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: error != null ? AppColors.error : AppColors.textSecondary),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, GlassNavBar.clearance),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _HistoryTile(
                      item: items[i],
                      onTap: () => _open(items[i]),
                      onLongPress: () => _hide(items[i]),
                      onPatient: () => _openPatient(items[i]),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.item, required this.onTap, required this.onLongPress, required this.onPatient});
  final AssessmentSummaryModel item;
  final VoidCallback onTap, onLongPress, onPatient;

  @override
  Widget build(BuildContext context) {
    final d = item.createdAt;
    final verdict = item.verdictStatus;
    final risk = item.risk;
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppColors.border)),
      child: ListTile(
        leading: IconButton(
          key: ValueKey('patient-visits-${item.assessmentId}'),
          tooltip: 'All visits of this patient',
          onPressed: onPatient,
          icon: const Icon(Icons.person_search_rounded, color: AppColors.primary),
        ),
        title: Text('${item.patientName} · ${item.patientCode}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          '${item.sessionCode} · ${d.day}/${d.month}/${d.year}'
          '${item.topConditionLabel == null ? '' : ' · ${item.topConditionLabel}'}'
          '${verdict == null ? '' : ' · ${verdict == 'Confirm' ? 'Confirmed' : 'Rejected'}'}',
        ),
        trailing: risk == null ? null : RiskBadge(level: risk),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}
