import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/image_crop.dart';
import 'package:glance_app/core/utils/image_quality.dart';
import 'package:glance_app/features/capture/data/datasources/remote/surface_validation_remote_datasource.dart';
import 'package:glance_app/features/capture/data/models/surface_validation_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/pages/capture_guide_page.dart';
import 'package:glance_app/features/capture/presentation/pages/gallery_crop_page.dart';
import 'package:glance_app/features/capture/presentation/widgets/surface_outline_painter.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';
import 'package:image_picker/image_picker.dart';

/// Live camera with framing outline, flash toggle and lighting warning.
/// Pops with the processed image path (String) when the user keeps a photo.
class CaptureCameraPage extends StatefulWidget {
  const CaptureCameraPage({
    super.key,
    required this.surface,
    required this.step,
    required this.total,
    this.validator,
    this.openGalleryFirst = false,
  });
  final BodySurface surface;
  final int step, total;

  /// true when the user chose "Upload from gallery" on the guide: the photo
  /// picker opens right away (the camera stays behind it as a fallback).
  final bool openGalleryFirst;

  /// Server surface pre-check (Option A). Injectable for tests.
  final SurfaceValidationRemoteDataSource? validator;

  @override
  State<CaptureCameraPage> createState() => _CaptureCameraPageState();
}

class _CaptureCameraPageState extends State<CaptureCameraPage> with WidgetsBindingObserver {
  static const double _lowLightLuma = 70; // FR-1.24 threshold (0-255)

  List<CameraDescription> _cams = [];
  CameraController? _cam;
  CameraLensDirection _lens = CameraLensDirection.back;
  FlashMode _flash = FlashMode.off;
  bool _ready = false, _busy = false, _lowLight = false;

  /// The photo just taken (or picked), shown frozen on screen while it is
  /// processed and checked, so the screen no longer looks like it is still
  /// taking a picture. null = live camera.
  String? _frozenPath;
  bool _frozenFromGallery = false;
  bool _checking = false;
  String? _error;
  double? _avgLuma;
  DateTime _lastCheck = DateTime.fromMillisecondsSinceEpoch(0);
  final _picker = ImagePicker();
  late final SurfaceValidationRemoteDataSource _validator =
      widget.validator ?? SurfaceValidationRemoteDataSource();
  Size _viewSize = Size.zero; // size of the camera view (for cropping)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
    if (widget.openGalleryFirst) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _gallery();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final c = _cam;
    _cam = null;
    if (c != null) {
      c.setFlashMode(FlashMode.off).catchError((_) {}).whenComplete(c.dispose);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive && !_busy) {
      final c = _cam;
      if (c != null) {
        setState(() {
          _cam = null;
          _ready = false;
        });
        c.dispose();
      }
    } else if (state == AppLifecycleState.resumed && _cam == null && !_busy) {
      _init();
    }
  }

  Future<void> _init() async {
    try {
      if (_cams.isEmpty) _cams = await availableCameras();
      if (_cams.isEmpty) {
        if (mounted) setState(() => _error = 'No camera found on this device.');
        return;
      }
      final desc = _cams.firstWhere((c) => c.lensDirection == _lens, orElse: () => _cams.first);

      final old = _cam;
      if (mounted) {
        setState(() {
          _cam = null;
          _ready = false;
          _avgLuma = null;
        });
      }
      await old?.dispose();

      final c = CameraController(
        desc,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.yuv420 : ImageFormatGroup.bgra8888,
      );
      await c.initialize();
      await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      try {
        await c.setFlashMode(_flash);
      } catch (_) {/* front camera has no flash */}
      await c.startImageStream(_onFrame);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _cam = c;
        _ready = true;
        _error = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = (e.code == 'CameraAccessDenied' || e.code == 'CameraAccessDeniedWithoutPrompt')
            ? 'Camera permission is denied. Allow camera access in Settings, or choose a photo from the gallery.'
            : 'The camera could not start. Close other camera apps and try again, or choose a photo from the gallery.';
      });
    }
  }

  // ---- Lighting detection (FR-1.24), throttled so preview stays at 30 FPS ----
  void _onFrame(CameraImage image) {
    final now = DateTime.now();
    if (now.difference(_lastCheck).inMilliseconds < 500) return;
    _lastCheck = now;

    final bytes = image.planes[0].bytes;
    var sum = 0.0;
    var count = 0;
    if (image.format.group == ImageFormatGroup.bgra8888) {
      for (var i = 0; i + 3 < bytes.length; i += 4 * 31) {
        sum += 0.114 * bytes[i] + 0.587 * bytes[i + 1] + 0.299 * bytes[i + 2];
        count++;
      }
    } else {
      for (var i = 0; i < bytes.length; i += 37) {
        sum += bytes[i];
        count++;
      }
    }
    if (count == 0) return;
    final luma = sum / count;
    _avgLuma = _avgLuma == null ? luma : _avgLuma! * 0.6 + luma * 0.4;
    final low = _avgLuma! < _lowLightLuma;
    if (low != _lowLight && mounted) setState(() => _lowLight = low);
  }

  Future<void> _cycleFlash() async {
    final next = switch (_flash) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.torch,
      _ => FlashMode.off,
    };
    setState(() => _flash = next);
    try {
      await _cam?.setFlashMode(next);
    } catch (_) {
      _snack('Flash is not available on this camera.');
    }
  }

  Future<void> _flip() async {
    if (_busy || _cams.length < 2) return;
    _lens = _lens == CameraLensDirection.back ? CameraLensDirection.front : CameraLensDirection.back;
    await _init();
  }

  Future<void> _stopStream() async {
    final c = _cam;
    if (c != null && c.value.isStreamingImages) {
      try {
        await c.stopImageStream();
      } catch (_) {}
    }
  }

  Future<void> _restartStream() async {
    final c = _cam;
    if (c != null && c.value.isInitialized && !c.value.isStreamingImages) {
      try {
        await c.startImageStream(_onFrame);
      } catch (_) {}
    }
  }

  Future<void> _capture() async {
    final c = _cam;
    if (c == null || !c.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      await _stopStream();
      final file = await c.takePicture();
      _freeze(file.path);
      final cropped = await _cropToFrame(file.path);
      await _review(cropped);
    } catch (_) {
      _snack('Could not capture the photo. Please try again.');
      _unfreeze();
      await _restartStream();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Keeps only the area inside the on-screen outline (not the whole frame).
  Future<String> _cropToFrame(String path) {
    final view = _viewSize == Size.zero ? MediaQuery.of(context).size : _viewSize;
    final region = widget.surface.cropRegion(view);
    // Preview is shown portrait: width / height = previewSize.height / .width.
    final ps = _cam?.value.previewSize;
    final previewAspect = (ps == null || ps.width == 0)
        ? null
        : math.min(ps.width, ps.height) / math.max(ps.width, ps.height);
    return cropImageToViewRegion(
      path: path,
      viewWidth: view.width,
      viewHeight: view.height,
      left: region.left,
      top: region.top,
      right: region.right,
      bottom: region.bottom,
      previewAspect: previewAspect,
    );
  }

  Future<void> _gallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final x = await _picker.pickImage(source: ImageSource.gallery);
      if (x != null) {
        await _stopStream();
        if (!mounted) return;
        final cropped = await Navigator.of(context).push<String>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => GalleryCropPage(surface: widget.surface, path: x.path),
          ),
        );
        if (cropped != null && mounted) {
          _freeze(cropped, fromGallery: true);
          await _review(cropped);
        } else {
          await _restartStream();
        }
      }
    } catch (_) {
      _snack('Could not open the gallery.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows [path] in place of the live camera.
  void _freeze(String path, {bool fromGallery = false}) {
    if (!mounted) return;
    setState(() {
      _frozenPath = path;
      _frozenFromGallery = fromGallery;
    });
  }

  /// Back to the live camera.
  void _unfreeze() {
    if (!mounted) return;
    setState(() {
      _frozenPath = null;
      _frozenFromGallery = false;
      _checking = false;
    });
  }

  /// Resize to 1024px + quality check, then preview (Keep / Retake).
  Future<void> _review(String path) async {
    try {
      await _reviewInner(path);
    } finally {
      _unfreeze();
    }
  }

  Future<void> _reviewInner(String path) async {
    QualityResult q;
    try {
      q = await processImage(path);
    } catch (_) {
      _snack('Could not read this image. Please try another.');
      await _restartStream();
      return;
    }
    if (!mounted) return;

    // Option A: ask the backend validator whether this photo really shows
    // the selected surface BEFORE the clinician can keep it.
    final check = await _checkSurface(q.path);
    if (!mounted) return;
    if (check != null && check.isValid) q = q.markSurfaceVerified();

    final keep = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ReviewPage(surface: widget.surface, quality: q, check: check),
      ),
    );
    if (!mounted) return;
    if (keep == true) {
      Navigator.of(context).pop(q); // surface overview uploads it with its scores
    } else {
      await _restartStream();
    }
  }

  /// Calls `POST /assessments/validate-surface` behind a small progress
  /// dialog. Returns null when the check could not run (offline, 5xx...):
  /// the photo may then still be kept, and the upload runs the same
  /// validation automatically (`skip_validation=false`, Option B).
  Future<SurfaceValidationResult?> _checkSurface(String path) async {
    // The captured photo stays on screen with a "Checking the photo..."
    // card over it (no dialog over the live camera).
    if (mounted) setState(() => _checking = true);
    try {
      final res = await _validator.validate(surface: widget.surface, filePath: path);
      // The banner only says "Invalid picture". Log the server's real verdict
      // (detected class + confidence) so rejections can be diagnosed.
      debugPrint('[surface-check] expected=${res.expectedSurface} '
          'detected=${res.detectedSurface} confidence=${res.confidence} '
          'threshold=${res.threshold} valid=${res.isValid} reason=${res.reason}');
      return res;
    } on ApiException {
      return null;
    } catch (_) {
      return null;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _showGuide() {
    Navigator.of(context).push<CaptureSource>(
      MaterialPageRoute(
        builder: (_) => CaptureGuidePage(initialSurface: widget.surface),
      ),
    );
  }

  IconData get _flashIcon => switch (_flash) {
        FlashMode.off => Icons.flash_off_rounded,
        FlashMode.auto => Icons.flash_auto_rounded,
        _ => Icons.flash_on_rounded,
      };

  String get _flashLabel => switch (_flash) {
        FlashMode.off => 'Off',
        FlashMode.auto => 'Auto',
        _ => 'On',
      };

  @override
  Widget build(BuildContext context) {
    final cam = _cam;
    final showPreview = _ready && cam != null && cam.value.isInitialized;
    final outlineColor = _lowLight ? AppColors.riskModerate : (showPreview ? AppColors.riskLow : Colors.white);

    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(builder: (context, constraints) {
        _viewSize = constraints.biggest;
        final frame = SurfaceOutline.frameRect(constraints.biggest, widget.surface);
        return Stack(
        fit: StackFit.expand,
        children: [
          if (showPreview)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: cam.value.previewSize!.height,
                height: cam.value.previewSize!.width,
                child: CameraPreview(cam),
              ),
            ),
          if (_frozenPath != null)
            ColoredBox(
              color: Colors.black,
              child: Image.file(
                File(_frozenPath!),
                key: const ValueKey('captured-photo'),
                fit: _frozenFromGallery ? BoxFit.contain : BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          if (_error != null) _ErrorView(message: _error!, onGallery: _gallery),
          if (_error == null && !_frozenFromGallery)
            CustomPaint(painter: OutlinePainter(surface: widget.surface, color: outlineColor)),

          if (_error == null && _frozenPath == null)
            Positioned(
              left: 24,
              right: 24,
              top: frame.bottom + 30,
              child: Text(
                widget.surface == BodySurface.nails
                    ? 'Move closer: the nail should fill the outline, not the whole finger'
                    : 'Fit only the ${widget.surface.label.toLowerCase()} inside the outline',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
                ),
              ),
            ),

          // Top bar: close, title, flash, help
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(widget.surface.label,
                                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                            Text('Surface ${widget.step} of ${widget.total}',
                                style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: showPreview ? _cycleFlash : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_flashIcon, color: _flash == FlashMode.off ? Colors.white : Colors.amber, size: 26),
                              Text(_flashLabel, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.help_outline_rounded, color: Colors.white, size: 26),
                        onPressed: _showGuide,
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: Text(widget.surface.instruction,
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.3)),
                ),
                if (_lowLight)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.riskModerate, borderRadius: BorderRadius.circular(12)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wb_twilight_rounded, color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text('Low lighting detected, please move to a brighter area',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Bottom controls: gallery, shutter, flip (hidden while a photo is frozen)
          if (_frozenPath == null)
            Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundButton(icon: Icons.photo_library_outlined, label: 'Gallery', onTap: _busy ? null : _gallery),
                    GestureDetector(
                      onTap: (showPreview && !_busy) ? _capture : null,
                      child: Opacity(
                        opacity: (showPreview && !_busy) ? 1 : 0.4,
                        child: Container(
                          width: 78,
                          height: 78,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
                          child: const DecoratedBox(decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
                        ),
                      ),
                    ),
                    _cams.length > 1
                        ? _RoundButton(icon: Icons.cameraswitch_outlined, label: 'Flip', onTap: _busy ? null : _flip)
                        : const SizedBox(width: 56),
                  ],
                ),
              ),
            ),
          ),

          if (_busy && _frozenPath != null)
            _CheckingCard(text: _checking ? 'Checking the photo...' : 'Preparing the photo...'),
          if (_busy && _frozenPath == null)
            const ColoredBox(
              color: Colors.black38,
              child: Center(child: CircularProgressIndicator(color: Colors.white)),
            ),
        ],
      );
      }),
    );
  }
}

/// Small card at the bottom of the frozen photo while it is being checked.
class _CheckingCard extends StatelessWidget {
  const _CheckingCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 36),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 24, backgroundColor: Colors.white24, child: Icon(icon, color: Colors.white)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onGallery});
  final String message;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white70, size: 56),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.4)),
            const SizedBox(height: 20),
            PrimaryButton(label: 'Choose from gallery', onPressed: onGallery),
          ],
        ),
      ),
    );
  }
}

/// Preview after capture: shows quality warnings (FR-1.26), Retake / Keep (FR-1.25).
class _ReviewPage extends StatelessWidget {
  const _ReviewPage({required this.surface, required this.quality, this.check});
  final BodySurface surface;
  final QualityResult quality;

  /// Server surface pre-check. null = could not run (upload will validate).
  final SurfaceValidationResult? check;

  /// Wrong body part / "other" / low confidence: the photo cannot be kept.
  bool get _rejected => check != null && !check!.isValid;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(surface.label)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                maxScale: 4,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: CroppedSurfacePreview(surface: surface, path: quality.path),
                  ),
                ),
              ),
            ),
            if (_rejected)
              SurfaceRejectedBanner(result: check!)
            else if (check == null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(12)),
                child: const Text(
                  'Surface check unavailable right now. The photo will be checked when it is uploaded.',
                  style: TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ),
            if (!_rejected && !quality.ok)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.riskModerate.withAlpha(230), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text('Image quality issue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 6),
                    if (quality.blurry)
                      const Text('• Photo looks blurry. Hold steady and tap to retake.', style: TextStyle(color: Colors.white)),
                    if (quality.tooDark)
                      const Text('• Lighting is insufficient. Move to a brighter area or turn on flash.',
                          style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Retake'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    // A rejected surface can NEVER be kept: only Retake.
                    child: PrimaryButton(
                      label: _rejected ? 'Keep' : (quality.ok ? 'Keep' : 'Keep anyway'),
                      onPressed: _rejected ? null : () => Navigator.pop(context, true),
                    ),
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

/// Red banner for a photo the backend validator rejected (wrong body part,
/// non-clinical object, or confidence below the threshold).
class SurfaceRejectedBanner extends StatelessWidget {
  const SurfaceRejectedBanner({super.key, required this.result});
  final SurfaceValidationResult result;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('surface-rejected-banner'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.error.withAlpha(235), borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(result.userMessage,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

/// Shows the kept photo ONLY inside the surface outline (oval for the mouth,
/// eye shape for the eye, nail shape for the nail). Everything outside the
/// outline stays black, so the review shows just the captured area.
class CroppedSurfacePreview extends StatelessWidget {
  const CroppedSurfacePreview({super.key, required this.surface, required this.path});
  final BodySurface surface;
  final String path;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: surface.cropAspect,
      child: LayoutBuilder(builder: (context, c) {
        final box = c.biggest;
        final shape = surface.outlineInBox(box);
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipPath(
              clipper: _PathClipper(shape),
              child: Image.file(File(path), fit: BoxFit.cover, gaplessPlayback: true),
            ),
            IgnorePointer(
              child: CustomPaint(painter: _ShapeStrokePainter(shape)),
            ),
          ],
        );
      }),
    );
  }
}

class _PathClipper extends CustomClipper<Path> {
  _PathClipper(this.shape);
  final Path shape;
  @override
  Path getClip(Size size) => shape;
  @override
  bool shouldReclip(_PathClipper old) => old.shape != shape;
}

class _ShapeStrokePainter extends CustomPainter {
  _ShapeStrokePainter(this.shape);
  final Path shape;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white70,
    );
  }

  @override
  bool shouldRepaint(_ShapeStrokePainter old) => old.shape != shape;
}
