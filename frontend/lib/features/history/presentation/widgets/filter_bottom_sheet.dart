import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart' show RiskLevel;
import 'package:glance_app/core/utils/risk_ui.dart';
import 'package:glance_app/features/history/domain/usecases/filter_history.dart';

/// Date range + risk category picker (FR-1.40). Pops the new filter.
Future<HistoryFilter?> showHistoryFilterSheet(BuildContext context, HistoryFilter current) {
  return showModalBottomSheet<HistoryFilter>(
    context: context,
    showDragHandle: true,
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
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
            const Text('Risk category', style: TextStyle(fontWeight: FontWeight.w700)),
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
              FilledButton(onPressed: () => Navigator.pop(context, _f), child: const Text('Apply')),
            ]),
          ],
        ),
      ),
    );
  }
}
