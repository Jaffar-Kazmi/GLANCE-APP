import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/widgets/heatmap_toggle.dart';

/// One surface: the captured photo (when it is still on this phone) with the
/// Grad-CAM heatmap PNG from GET /v1/heatmaps/{id} drawn on top.
/// The heatmap is protected, so it is downloaded with the Bearer token and
/// shown from memory (Image.memory), as the guide says (Step 3.1).
/// The heatmap starts Off; the clinician turns it On to see it and Off again
/// to look at the plain photo, as often as they like.
class HeatmapViewer extends StatefulWidget {
  const HeatmapViewer({
    super.key,
    required this.heatmap,
    required this.api,
    this.localImagePath,
    this.fallbackUncertainty,
  });

  final HeatmapModel heatmap;
  final ResultRemoteDataSource api;

  /// The photo taken in this session. Null when opened later from History
  /// (the server never sends the original photo back).
  final String? localImagePath;

  /// Overall uncertainty, shown when the server has no per-surface value
  /// (older results). With one surface per screening they are the same.
  final double? fallbackUncertainty;

  @override
  State<HeatmapViewer> createState() => _HeatmapViewerState();
}

class _HeatmapViewerState extends State<HeatmapViewer> {
  late Future<Uint8List> _bytes;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _bytes = widget.api.heatmapBytes(widget.heatmap.heatmapId);
  }

  void _retry() => setState(() => _bytes = widget.api.heatmapBytes(widget.heatmap.heatmapId));

  Widget _base() {
    final path = widget.localImagePath;
    if (path == null) return Container(color: const Color(0xFF1E2A36));
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(color: const Color(0xFF1E2A36)),
    );
  }

  /// Shown while the heatmap is Off. Over a photo it is a small chip so the
  /// photo stays visible; with no photo (opened from History) it is centred.
  Widget _offHint() {
    const text = Text('Heatmap off. Tap On to show it.',
        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600));
    if (widget.localImagePath == null) return const Center(child: text);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
        child: text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.heatmap;
    final share = h.contribution;
    final uncertainty = h.uncertainty ?? widget.fallbackUncertainty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A result block heatmap has its own heading ("Disease model heatmap").
                    Text(h.title ?? h.surfaceLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    if (share != null)
                      Text('Contribution to result: ${(share * 100).round()}%',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    // FR-1.33: how reliable the prediction is for THIS surface.
                    if (uncertainty != null)
                      Text(
                        'Uncertainty: ${(uncertainty * 100).round()}%',
                        key: ValueKey('surface-uncertainty-${h.heatmapId}'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
                      ),
                  ],
                ),
              ),
              const Text('Heatmap', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(width: 8),
              HeatmapToggle(isOn: _show, onChanged: (v) => setState(() => _show = v)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _base(),
                  FutureBuilder<Uint8List>(
                    future: _bytes,
                    builder: (context, snap) {
                      if (!_show) return _offHint();
                      if (snap.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white));
                      }
                      if (snap.hasError || snap.data == null || snap.data!.isEmpty) {
                        final err = snap.error;
                        final msg = err is ApiException ? err.message : 'Could not load the heatmap.';
                        return Container(
                          color: Colors.black54,
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(msg, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                              TextButton.icon(
                                onPressed: _retry,
                                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                                label: const Text('Retry', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        );
                      }
                      return Image.memory(
                        snap.data!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Text('Heatmap could not be displayed', style: TextStyle(color: Colors.white)),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          // Required line: a heatmap is not an explanation (model guide, section 8).
          const Text(
            kHeatmapCaption,
            key: ValueKey('heatmap-caption'),
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Shown under every heatmap.
const String kHeatmapCaption = 'Shows where the model looked, not why';
