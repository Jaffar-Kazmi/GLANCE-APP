import 'dart:io';

import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/image_quality.dart';
import 'package:glance_app/features/assessment/data/datasources/remote/assessment_remote_datasource.dart';
import 'package:glance_app/features/capture/data/models/surface_validation_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/widgets/body_surface_icon.dart';
import 'package:glance_app/features/capture/presentation/widgets/coming_soon_surface.dart';
import 'package:glance_app/features/assessment/presentation/pages/processing_page.dart';
import 'package:glance_app/features/capture/presentation/pages/capture_camera_page.dart';
import 'package:glance_app/features/capture/presentation/pages/capture_guide_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Shows the surface cards, lets the user capture each one, then analyse.
///
/// Phase 2: only [BodySurface.active] surfaces can be captured. The others
/// are shown blurred with their "Surface N — Coming Soon" title.
class SurfaceOverviewPage extends StatefulWidget {
  const SurfaceOverviewPage({super.key, required this.session, this.api});
  final ScreeningSession session;

  /// Only for tests: a fake API.
  final AssessmentRemoteDataSource? api;

  @override
  State<SurfaceOverviewPage> createState() => _SurfaceOverviewPageState();
}

class _SurfaceOverviewPageState extends State<SurfaceOverviewPage> {
  ScreeningSession get _s => widget.session;
  bool _guideShown = false;

  late final AssessmentRemoteDataSource _api = widget.api ?? AssessmentRemoteDataSource();
  final Set<BodySurface> _uploading = {};
  final Set<BodySurface> _failed = {};
  final Map<BodySurface, QualityResult> _quality = {};

  /// Surfaces whose last photo the backend validator rejected (HTTP 422).
  /// While a surface is here, Analyze is blocked until it is recaptured
  /// or explicitly skipped.
  final Map<BodySurface, SurfaceValidationResult> _rejected = {};

  List<BodySurface> get _active => BodySurface.active;

  @override
  void initState() {
    super.initState();
    // reopened draft: photos that never reached the server need a retry
    _failed.addAll(_s.images.keys.where((b) => !_s.uploaded.contains(b)));
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// POST /assessments/{id}/images. Same surface again = server replaces it.
  Future<void> _upload(BodySurface surface) async {
    final aid = _s.assessmentId;
    final path = _s.images[surface];
    if (aid == null || path == null) return;
    setState(() {
      _uploading.add(surface);
      _failed.remove(surface);
    });
    try {
      final q = _quality[surface] ?? await processImage(path);
      _quality[surface] = q;
      await _api.uploadImage(
        assessmentId: aid,
        surface: surface,
        filePath: q.path,
        lightingScore: (q.brightness / 255).clamp(0.0, 1.0).toDouble(),
        blurScore: q.sharpness,
        qualityPassed: q.ok,
        // Skip the server check ONLY if this exact file already passed
        // /validate-surface; otherwise the backend validates (Option B).
        skipValidation: q.surfaceVerified,
      );
      _s.uploaded.add(surface);
      _autoSaveDraft();
    } on ApiException catch (e) {
      final rejection = SurfaceValidationResult.fromRejection(e);
      if (rejection != null) {
        await _onRejected(surface, rejection);
        return;
      }
      _failed.add(surface);
      _snack('Upload failed: ${e.message}');
    } catch (_) {
      _failed.add(surface);
      _snack('Could not upload this photo. Tap retry.');
    } finally {
      if (mounted) setState(() => _uploading.remove(surface));
    }
  }

  /// HTTP 422 from the upload: wrong body part, "other" object, or
  /// confidence below the threshold. The photo is dropped (it never counts
  /// as captured) and the clinician is asked to recapture.
  Future<void> _onRejected(BodySurface surface, SurfaceValidationResult r) async {
    if (!mounted) return;
    setState(() {
      _s.images.remove(surface);
      _s.uploaded.remove(surface);
      _quality.remove(surface);
      _failed.remove(surface);
      _rejected[surface] = r;
    });
    final recapture = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('surface-rejected-dialog'),
        icon: const Icon(Icons.error_outline_rounded, color: AppColors.error),
        title: Text('${surface.label}: photo rejected'),
        content: Text(r.userMessage),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Later')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Recapture')),
        ],
      ),
    );
    if (recapture == true && mounted) await _capture(surface);
  }

  /// FR-1.25: delete a captured photo before submission.
  Future<void> _delete(BodySurface surface) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${surface.label} photo?'),
        content: const Text('The photo will be removed from this screening.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final aid = _s.assessmentId;
    if (aid != null && _s.uploaded.contains(surface)) {
      try {
        await _api.deleteImage(assessmentId: aid, surface: surface);
      } on ApiException catch (e) {
        _snack('Could not delete the photo: ${e.message}');
        return;
      }
    }
    setState(() {
      _s.images.remove(surface);
      _s.uploaded.remove(surface);
      _quality.remove(surface);
      _failed.remove(surface);
      _rejected.remove(surface);
    });
  }

  Future<void> _openGuide() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CaptureGuidePage()),
    );
  }

  Future<void> _capture(BodySurface surface) async {
    if (!surface.isActive) return; // Phase 2 surfaces cannot be captured
    // FR-1.53: show the visual guide before the first capture.
    if (!_guideShown) {
      _guideShown = true;
      final go = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => CaptureGuidePage(initialSurface: surface, startCapture: true),
        ),
      );
      if (go != true || !mounted) return;
    }
    final q = await Navigator.of(context).push<QualityResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CaptureCameraPage(
          surface: surface,
          step: _active.indexOf(surface) + 1,
          total: _active.length,
        ),
      ),
    );
    if (q == null || !mounted) return;
    setState(() {
      _s.images[surface] = q.path;
      _s.uploaded.remove(surface);
      _quality[surface] = q;
      _rejected.remove(surface);
    });
    await _upload(surface);
  }

  Future<void> _analyze() async {
    if (_s.capturedCount == 0) return;
    if (_uploading.isNotEmpty) {
      _snack('Photos are still uploading. Please wait a moment.');
      return;
    }
    if (_failed.isNotEmpty) {
      _snack('Some photos did not upload. Tap the retry button on them first.');
      return;
    }
    if (_rejected.isNotEmpty) {
      // Strict rejection: never analyse while a rejected surface is pending.
      final names = _rejected.keys.map((b) => b.label).join(', ');
      _snack('Recapture the rejected surface first ($names), or delete it.');
      return;
    }
    if (!_s.isComplete) {
      final missing = _s.missingSurfaces.map((b) => b.label).join(', ');
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Surfaces missing'),
          content: Text('One or more surfaces are missing. Do you still want to proceed?\n\nNot captured: $missing'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Capture more')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Proceed')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ProcessingPage(session: _s)),
    );
  }

  /// FR-1.49 / FR-1.52.2: the first stored photo makes the session a draft
  /// (it already is one on the server), so leaving the screen never loses it.
  void _autoSaveDraft() {
    if (DemoStore.I.drafts.contains(_s)) return;
    DemoStore.I.saveDraft(_s);
    _snack('Draft auto-saved');
  }

  void _saveDraft() {
    DemoStore.I.saveDraft(_s);
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draft saved')));
  }

  @override
  Widget build(BuildContext context) {
    final done = _s.capturedCount;
    return Scaffold(
      appBar: AppBar(
        title: Text('${_s.name} · ${_s.id}', style: const TextStyle(fontSize: 16)),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            onPressed: _openGuide,
            tooltip: 'Capture guide',
            icon: const Icon(Icons.menu_book_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text('Capture ${_active.length} surfaces', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                    const Spacer(),
                    Text('$done / ${_active.length}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                  ]),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: done / _active.length,
                      minHeight: 8,
                      backgroundColor: AppColors.border,
                      color: AppColors.riskLow,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                children: [
                  for (final b in BodySurface.values)
                    if (b.isActive)
                      _SurfaceCard(
                        surface: b,
                        path: _s.images[b],
                        uploading: _uploading.contains(b),
                        failed: _failed.contains(b),
                        rejection: _rejected[b],
                        onTap: () => _capture(b),
                        onRetry: () => _upload(b),
                        onDelete: () => _delete(b),
                      )
                    else
                      // Phase 2: blurred, non-interactive placeholder card.
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ComingSoonSurface(
                          surface: b,
                          child: _SurfaceCard(
                            surface: b,
                            path: null,
                            uploading: false,
                            failed: false,
                            onTap: null,
                            onRetry: null,
                            onDelete: null,
                            dense: true,
                          ),
                        ),
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        side: const BorderSide(color: AppColors.borderStrong),
                      ),
                      onPressed: _saveDraft,
                      child: const Text('Save draft'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: PrimaryButton(label: 'Analyze', onPressed: done == 0 ? null : _analyze),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({
    required this.surface,
    required this.path,
    required this.uploading,
    required this.failed,
    required this.onTap,
    required this.onRetry,
    required this.onDelete,
    this.rejection,
    this.dense = false,
  });
  final BodySurface surface;
  final String? path;
  final bool uploading, failed;
  final VoidCallback? onTap, onRetry, onDelete;

  /// Set when the backend validator rejected the last photo (HTTP 422).
  final SurfaceValidationResult? rejection;

  /// true inside a Coming Soon placeholder (no bottom padding of its own).
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final captured = path != null;
    final rejected = rejection != null;
    final String status;
    final Color statusColor;
    if (rejected) {
      status = 'Rejected · tap to recapture';
      statusColor = AppColors.error;
    } else if (!captured) {
      status = 'Not captured yet';
      statusColor = AppColors.textSecondary;
    } else if (uploading) {
      status = 'Uploading and checking...';
      statusColor = AppColors.riskLow;
    } else if (failed) {
      status = 'Upload failed · tap retry';
      statusColor = AppColors.error;
    } else {
      status = 'Uploaded · tap to retake';
      statusColor = AppColors.riskLow;
    }
    final borderColor = rejected ? AppColors.error : (captured ? AppColors.riskLow : AppColors.border);
    return Padding(
      padding: EdgeInsets.only(bottom: dense ? 0 : 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('surface-card-${surface.name}'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor, width: captured || rejected ? 1.6 : 1),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 64,
                    height: 64,
                    color: AppColors.mist,
                    child: captured
                        ? Image.file(File(path!), fit: BoxFit.cover)
                        : Icon(surface.icon, color: AppColors.primary, size: 30),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(surface.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: AppColors.textPrimary)),
                      const SizedBox(height: 3),
                      Text(status, style: TextStyle(fontSize: 12.5, color: statusColor)),
                      if (rejected) ...[
                        const SizedBox(height: 3),
                        Text(
                          rejection!.userMessage,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                if (uploading)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
                  )
                else if (rejected)
                  const Icon(Icons.replay_rounded, color: AppColors.error)
                else if (failed)
                  IconButton(icon: const Icon(Icons.refresh_rounded, color: AppColors.error), onPressed: onRetry)
                else if (captured) ...[
                  IconButton(
                    tooltip: 'Delete photo',
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textHint),
                    onPressed: onDelete,
                  ),
                  const Icon(Icons.check_circle_rounded, color: AppColors.riskLow),
                ] else
                  const Icon(Icons.camera_alt_outlined, color: AppColors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
