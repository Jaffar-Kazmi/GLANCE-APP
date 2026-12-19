import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/widgets/body_surface_icon.dart';
import 'package:glance_app/features/capture/presentation/widgets/surface_outline_painter.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Visual capture guide (FR-1.53): correct distance, lighting and a sample
/// reference photo for each ACTIVE surface (Phase 2: Tongue/Palm hidden), shown before capturing.
///
/// How the user wants to add the photo after reading the guide.
enum CaptureSource { camera, gallery }

/// Pops with a [CaptureSource] when the user taps a bottom button
/// ("Got it" just closes it).
class CaptureGuidePage extends StatefulWidget {
  const CaptureGuidePage({
    super.key,
    this.initialSurface = BodySurface.oral,
    this.startCapture = false,
  });

  final BodySurface initialSurface;

  /// true  -> button says "Start capturing" (shown before the first capture)
  /// false -> button says "Got it" (opened just to read the guide)
  final bool startCapture;

  @override
  State<CaptureGuidePage> createState() => _CaptureGuidePageState();
}

class _GuideInfo {
  const _GuideInfo({
    required this.distance,
    required this.lighting,
    required this.dos,
    required this.donts,
  });

  final String distance;
  final String lighting;
  final List<String> dos;
  final List<String> donts;
}

// NOTE: distances and lighting advice are sensible defaults.
// Ask your clinical supervisor to confirm them for the final app.
const Map<BodySurface, _GuideInfo> _guide = {
  BodySurface.oral: _GuideInfo(
    distance: '10-15 cm',
    lighting: 'Face a window or bright lamp so light falls on the mouth.',
    dos: [
      'Keep the camera level with the mouth',
      'Show the gums and inner cheeks clearly',
    ],
    donts: [
      'Do not shoot from far away',
      'Do not let the light come from behind',
    ],
  ),
  BodySurface.nails: _GuideInfo(
    distance: '15-20 cm',
    lighting: 'Bright, even light from above or the side. No shadows on the fingers.',
    // FR-1.23.1 / FR-1.23.2: one nail, close-up, plain uniform background.
    dos: [
      'Capture ONE fingernail only, close-up, filling the outline',
      'Place the finger on a plain, uncluttered, uniform background',
      'Show the nail bed facing the camera',
    ],
    donts: [
      'Do not photograph several fingers or the whole hand',
      'Do not leave nail polish or gel on',
      'Do not use a patterned or busy background',
    ],
  ),
  BodySurface.conjunctiva: _GuideInfo(
    distance: '8-12 cm',
    lighting: 'Soft daylight. Do not use flash, it causes glare on the eye.',
    dos: [
      'Ask the patient to look up',
      'Gently pull the lower eyelid down',
    ],
    donts: [
      'Do not use flash',
      'Do not press on the eye',
    ],
  ),
  BodySurface.tongue: _GuideInfo(
    distance: '12-15 cm',
    lighting: 'Natural light facing the patient. Avoid dim rooms.',
    dos: [
      'Stick the tongue out fully and relax it',
      'Capture the top surface',
    ],
    donts: [
      'Do not curl the tongue',
      'Do not capture in low light',
    ],
  ),
  BodySurface.palm: _GuideInfo(
    distance: '20-25 cm',
    lighting: 'Bright, even light over the palm. Keep your own shadow off it.',
    dos: [
      'Open the hand flat, fingers together',
      'Fill the frame with the palm',
    ],
    donts: [
      'Do not let a shadow fall on the palm',
      'Do not tilt the phone',
    ],
  ),
};

class _CaptureGuidePageState extends State<CaptureGuidePage> {
  final List<BodySurface> _surfaces = BodySurface.active;
  late final PageController _pages;
  late int _index;

  @override
  void initState() {
    super.initState();
    // Phase 2: the guide only covers the surfaces that can be captured now.
    _index = _surfaces.indexOf(widget.initialSurface).clamp(0, _surfaces.length - 1);
    _pages = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int i) {
    _pages.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Capture guide'),
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Surface selector
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _surfaces.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final s = _surfaces[i];
                  final selected = i == _index;
                  return GestureDetector(
                    onTap: () => _goTo(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary : Colors.white,
                        borderRadius: BorderRadius.circular(23),
                        border: Border.all(
                          color: selected ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            s.icon,
                            size: 18,
                            color: selected ? Colors.white : AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            s.label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _surfaces.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => _SurfaceGuide(surface: _surfaces[i]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    label: widget.startCapture ? 'Start capturing' : 'Got it',
                    onPressed: () => Navigator.of(context)
                        .pop(widget.startCapture ? CaptureSource.camera : null),
                  ),
                  if (widget.startCapture) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Upload from gallery'),
                        onPressed: () => Navigator.of(context).pop(CaptureSource.gallery),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SurfaceGuide extends StatelessWidget {
  const _SurfaceGuide({required this.surface});

  final BodySurface surface;

  @override
  Widget build(BuildContext context) {
    final info = _guide[surface]!;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            surface.label,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDeep,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            surface.instruction,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),

          // Illustration: body part, phone and distance
          Container(
            height: 190,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: CustomPaint(
                painter: _GuidePainter(surface: surface, distance: info.distance),
              ),
            ),
          ),
          const SizedBox(height: 14),

          _InfoTile(
            icon: Icons.straighten_rounded,
            title: 'Distance',
            text: info.distance,
          ),
          const SizedBox(height: 10),
          _InfoTile(
            icon: Icons.wb_sunny_outlined,
            title: 'Lighting',
            text: info.lighting,
          ),
          const SizedBox(height: 16),

          // Do / Don't badges
          const Row(
            children: [
              Expanded(
                child: _Badge(
                  icon: Icons.blur_on_rounded,
                  ring: Icons.block_rounded,
                  color: AppColors.riskHigh,
                  label: 'Avoid blur',
                ),
              ),
              Expanded(
                child: _Badge(
                  icon: Icons.stay_current_portrait_rounded,
                  ring: Icons.check_circle_outline_rounded,
                  color: AppColors.riskLow,
                  label: 'Hold steady',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          for (final d in info.dos)
            _Bullet(icon: Icons.check_circle_rounded, color: AppColors.riskLow, text: d),
          for (final d in info.donts)
            _Bullet(icon: Icons.cancel_rounded, color: AppColors.riskHigh, text: d),
          const SizedBox(height: 14),

          // Sample reference photo (add the file to assets/guides/)
          const Text(
            'Sample reference photo',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDeep,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Image.asset(
                'assets/guides/${surface.name}.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: AppColors.primary.withAlpha(18),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.image_outlined,
                          size: 34, color: AppColors.textHint),
                      const SizedBox(height: 6),
                      Text(
                        'Add assets/guides/${surface.name}.jpg',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withAlpha(16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 14.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.icon,
    required this.ring,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final IconData ring;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 52,
          height: 52,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(ring, size: 52, color: color),
              Icon(icon, size: 24, color: color),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws: body part outline (left), phone (right), distance arrow, light.
class _GuidePainter extends CustomPainter {
  _GuidePainter({required this.surface, required this.distance});

  final BodySurface surface;
  final String distance;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height * 0.55;

    // --- body part ---
    final partW = size.width * 0.30;
    final partRect = Rect.fromCenter(
      center: Offset(size.width * 0.26, cy),
      width: partW,
      height: partW / SurfaceOutline.aspect(surface),
    );
    final part = SurfaceOutline.path(surface, partRect);
    canvas.drawPath(part, Paint()..color = AppColors.primary.withAlpha(45));
    canvas.drawPath(
      part,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = AppColors.primary,
    );

    // --- phone ---
    final phoneRect = Rect.fromCenter(
      center: Offset(size.width * 0.82, cy),
      width: 64,
      height: 116,
    );
    final phone = RRect.fromRectAndRadius(phoneRect, const Radius.circular(12));
    canvas.drawRRect(phone, Paint()..color = AppColors.primaryDeep);
    final screen = RRect.fromRectAndRadius(
      phoneRect.deflate(5).translate(0, 4),
      const Radius.circular(8),
    );
    canvas.drawRRect(screen, Paint()..color = const Color(0xFF3A4F66));
    // camera dot
    canvas.drawCircle(
      Offset(phoneRect.center.dx, phoneRect.top + 6.5),
      2.2,
      Paint()..color = Colors.white70,
    );
    // small outline on the phone screen
    final miniW = screen.width * 0.62;
    final miniRect = Rect.fromCenter(
      center: screen.center,
      width: miniW,
      height: miniW / SurfaceOutline.aspect(surface),
    );
    canvas.drawPath(
      SurfaceOutline.path(surface, miniRect),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.white,
    );

    // --- distance arrow ---
    final x1 = partRect.right + 22;
    final x2 = phoneRect.left - 12;
    final arrow = Paint()
      ..color = AppColors.riskModerate
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 7.0, gap = 5.0;
    var x = x1 + 6;
    while (x < x2 - 6) {
      canvas.drawLine(Offset(x, cy), Offset(math.min(x + dash, x2 - 6), cy), arrow);
      x += dash + gap;
    }
    void head(double tipX, double dir) {
      canvas.drawLine(Offset(tipX, cy), Offset(tipX + dir * 7, cy - 5), arrow);
      canvas.drawLine(Offset(tipX, cy), Offset(tipX + dir * 7, cy + 5), arrow);
    }

    head(x1, 1);
    head(x2, -1);

    final tp = TextPainter(
      text: TextSpan(
        text: distance,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: AppColors.riskModerate,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((x1 + x2) / 2 - tp.width / 2, cy - tp.height - 8));

    // --- light (sun) ---
    const sun = Offset(28, 28);
    final sunPaint = Paint()
      ..color = AppColors.riskModerate
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(sun, 7, Paint()..color = AppColors.riskModerate);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final dx = math.cos(a), dy = math.sin(a);
      canvas.drawLine(
        sun + Offset(dx * 12, dy * 12),
        sun + Offset(dx * 17, dy * 17),
        sunPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) =>
      old.surface != surface || old.distance != distance;
}
