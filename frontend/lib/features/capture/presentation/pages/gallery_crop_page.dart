import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:glance_app/core/utils/image_crop.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/widgets/surface_outline_painter.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// For photos chosen from the gallery: drag and pinch the photo so the body
/// part sits inside the outline, then only that area is kept.
/// Pops with the cropped image path, or null if cancelled.
class GalleryCropPage extends StatefulWidget {
  const GalleryCropPage({super.key, required this.surface, required this.path});

  final BodySurface surface;
  final String path;

  @override
  State<GalleryCropPage> createState() => _GalleryCropPageState();
}

class _GalleryCropPageState extends State<GalleryCropPage> {
  final TransformationController _tc = TransformationController();
  Size? _imgSize; // pixel size of the photo
  Size _view = Size.zero;
  Size _disp = Size.zero; // size the photo is drawn at (scale 1)
  bool _placed = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  Future<void> _loadSize() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final size = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      codec.dispose();
      if (!mounted) return;
      setState(() => _imgSize = size);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not read this image.');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirm() async {
    if (_busy || _disp.width <= 0 || _disp.height <= 0) return;

    final frame = SurfaceOutline.frameRect(_view, widget.surface);
    var region = SurfaceOutline.path(widget.surface, frame).getBounds();
    region = region.inflate(math.max(region.width, region.height) * 0.04);

    // View coordinates -> photo coordinates (undo the pan / zoom).
    // The viewer only pans and zooms, so: view = child * scale + translation.
    final m = _tc.value;
    final scale = m.getMaxScaleOnAxis();
    final tx = m.storage[12];
    final ty = m.storage[13];
    Offset toPhoto(Offset p) => Offset((p.dx - tx) / scale, (p.dy - ty) / scale);
    final a = toPhoto(region.topLeft);
    final b = toPhoto(region.bottomRight);

    double fx(double v) => (v / _disp.width).clamp(0.0, 1.0).toDouble();
    double fy(double v) => (v / _disp.height).clamp(0.0, 1.0).toDouble();

    final left = fx(a.dx), top = fy(a.dy), right = fx(b.dx), bottom = fy(b.dy);
    if (right - left < 0.04 || bottom - top < 0.04) {
      _snack('Move the photo so the body part is inside the outline.');
      return;
    }

    setState(() => _busy = true);
    try {
      final out = await cropImageToFraction(
        path: widget.path,
        left: left,
        top: top,
        right: right,
        bottom: bottom,
      );
      if (mounted) Navigator.of(context).pop(out);
    } catch (_) {
      _snack('Could not crop this photo. Please try another.');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final view = constraints.biggest;
          _view = view;
          final img = _imgSize;

          if (_error != null) {
            return Center(
              child: Text(_error!, style: const TextStyle(color: Colors.white)),
            );
          }
          if (img == null) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          }

          // Start with the whole photo visible and centered.
          final s = math.min(view.width / img.width, view.height / img.height);
          _disp = Size(img.width * s, img.height * s);
          if (!_placed) {
            _placed = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _tc.value = Matrix4.translationValues(
                (view.width - _disp.width) / 2,
                (view.height - _disp.height) / 2,
                0,
              );
            });
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                transformationController: _tc,
                constrained: false,
                minScale: 0.2,
                maxScale: 10,
                boundaryMargin: const EdgeInsets.all(double.infinity),
                child: SizedBox(
                  width: _disp.width,
                  height: _disp.height,
                  child: Image.file(File(widget.path), fit: BoxFit.fill),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: OutlinePainter(
                    surface: widget.surface,
                    color: Colors.white,
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white, size: 28),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            const Text(
                              'Adjust photo',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Drag and pinch so the ${widget.surface.label.toLowerCase()} fills the outline',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                    child: PrimaryButton(
                      label: 'Use this area',
                      isLoading: _busy,
                      onPressed: _confirm,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
