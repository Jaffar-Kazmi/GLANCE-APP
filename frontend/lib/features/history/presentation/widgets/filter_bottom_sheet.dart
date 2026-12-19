import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/history/domain/usecases/filter_history.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart' show conditionLabel, kConditionCodes;

/// FR-1.40 filter: date range, patient identifier, condition category
/// (+ risk level). Pops the new filter.
Future<HistoryFilter?> showHistoryFilterSheet(BuildContext context, HistoryFilter current) {
  return showModalBottomSheet<HistoryFilter>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true, // keyboard for the patient ID field
    builder: (ctx) => _FilterSheet(initial: current),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});
  final HistoryFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late HistoryFilter _f = widget.initial;
  late final TextEditingController _patientId = TextEditingController(text: widget.initial.patientId);

  @override
  void dispose() {
    _patientId.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _f.range,
    );
    if (picked != null) setState(() => _f = _f.copyWith(range: picked));
  }

  @override
  Widget build(BuildContext context) {
    final range = _f.range;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Filter screenings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            const Text('Date range', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range_rounded),
                  label: Text(range == null ? 'Any date' : '${_fmt(range.start)} - ${_fmt(range.end)}'),
                ),
              ),
              if (range != null)
                IconButton(
                  tooltip: 'Clear dates',
                  onPressed: () => setState(() => _f = _f.copyWith(clearRange: true)),
                  icon: const Icon(Icons.close_rounded),
                ),
            ]),
            const SizedBox(height: 14),
            const Text('Patient identifier', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            TextField(
              key: const Key('filter-patient-id'),
              controller: _patientId,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                hintText: 'Patient ID, e.g. A7K9P2',
                prefixIcon: const Icon(Icons.badge_outlined),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onChanged: (v) => _f = _f.copyWith(patientId: v),
            ),
            const SizedBox(height: 14),
            const Text('Condition category', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final c in kConditionCodes)
                  FilterChip(
                    key: Key('filter-condition-$c'),
                    label: Text(conditionLabel(c)),
                    selected: _f.conditions.contains(c),
                    onSelected: (on) => setState(() {
                      final next = {..._f.conditions};
                      on ? next.add(c) : next.remove(c);
                      _f = _f.copyWith(conditions: next);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text('Risk level', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final r in RiskLevel.values)
                  FilterChip(
                    label: Text(r.label),
                    selected: _f.risks.contains(r),
                    onSelected: (on) => setState(() {
                      final next = {..._f.risks};
                      on ? next.add(r) : next.remove(r);
                      _f = _f.copyWith(risks: next);
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(children: [
              TextButton(
                onPressed: () => Navigator.pop(context, const HistoryFilter()),
                child: const Text('Reset'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(context, _f.copyWith(patientId: _patientId.text.trim())),
                child: const Text('Apply'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
