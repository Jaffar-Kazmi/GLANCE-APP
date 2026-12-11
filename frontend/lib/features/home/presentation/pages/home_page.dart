import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/widgets/coming_soon_surface.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/core/utils/intro_gate.dart';
import 'package:glance_app/features/auth/presentation/widgets/glance_body_painter.dart';
import 'package:glance_app/features/home/presentation/widgets/bottom_nav_bar.dart';
import 'package:glance_app/features/capture/presentation/pages/surface_overview_page.dart';
import 'package:glance_app/features/patient/presentation/pages/patient_form_page.dart';
import 'package:glance_app/shared/widgets/disclaimer_banner.dart';
import 'package:glance_app/shared/widgets/risk_badge.dart';

/// Dashboard: New Screening, 5 surfaces, Drafts, Recent assessments.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.onSeeAll});
  final VoidCallback? onSeeAll;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  VoidCallback? get onSeeAll => widget.onSeeAll;

  @override
  void initState() {
    super.initState();
    // GET /v1/assessments: stats + recent list (after the first frame, so the
    // store never notifies while the tree is still being built)
    WidgetsBinding.instance.addPostFrameCallback((_) => HistoryStore.I.refresh());
  }

  void _push(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([DemoStore.I, HistoryStore.I]),
      builder: (context, _) {
        final s = DemoStore.I;
        final history = HistoryStore.I.items;
        final high = history.where((e) => e.risk == RiskLevel.high).length;
        return Column(
          children: [
            _Header(name: s.userName),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, GlassNavBar.clearance),
                children: [
                  _Reveal(0, child: _StartCard(onTap: () => _push(context, const PatientFormPage()))),
                  const SizedBox(height: 16),
                  _Reveal(1, child: Row(children: [
                    _Stat(label: 'Screenings', value: '${history.length}', icon: Icons.fact_check_outlined),
                    const SizedBox(width: 12),
                    _Stat(label: 'Drafts', value: '${s.drafts.length}', icon: Icons.edit_note_rounded),
                    const SizedBox(width: 12),
                    _Stat(label: 'High risk', value: '$high', icon: Icons.warning_amber_rounded, color: AppColors.riskHigh),
                  ])),
                  const SizedBox(height: 22),
                  // Phase 2: 3 active surfaces + 2 blurred "Coming Soon" chips.
                  _Reveal(2, child: _Title('${BodySurface.active.length} surfaces we capture')),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 60,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: BodySurface.values.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final b = BodySurface.values[i];
                        final chip = Container(
                          width: 104,
                          decoration: _card(),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(b.label,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                              ),
                            ],
                          ),
                        );
                        // Phase 2 surfaces: blurred chip with the Coming Soon title.
                        return b.isActive
                            ? chip
                            : SizedBox(
                                width: 104,
                                child: ComingSoonSurface(surface: b, compact: true, child: chip),
                              );
                      },
                    ),
                  ),
                  if (s.drafts.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const _Title('Continue drafts'),
                    const SizedBox(height: 10),
                    for (final d in s.drafts)
                      _Tile(
                        title: '${d.name} · ${d.id}',
                        subtitle: '${d.capturedCount}/${BodySurface.active.length} surfaces captured',
                        leading: Icons.edit_note_rounded,
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: AppColors.textHint),
                          onPressed: () => s.deleteDraft(d),
                        ),
                        onTap: () => _push(context, SurfaceOverviewPage(session: d)),
                      ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const _Title('Recent assessments'),
                      TextButton(onPressed: onSeeAll, child: const Text('See all')),
                    ],
                  ),
                  if (history.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: Text('No screenings yet. Tap "New Screening" to begin.',
                            style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    )
                  else
                    for (final r in history.take(3))
                      _Tile(
                        title: '${r.patientName} · ${r.patientCode}',
                        subtitle: '${r.sessionCode} · ${r.createdAt.day}/${r.createdAt.month}/${r.createdAt.year}',
                        leading: Icons.assignment_turned_in_outlined,
                        trailing: r.risk == null ? const SizedBox.shrink() : RiskBadge(level: r.risk!),
                        onTap: () => _push(context, ResultsPage(assessmentId: r.assessmentId, readOnly: true)),
                      ),
                  const SizedBox(height: 16),
                  const DisclaimerBanner(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

BoxDecoration _card() => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    );

/// Time-based greeting, e.g. "Good Morning".
String _greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return 'Good Morning,';
  if (h < 17) return 'Good Afternoon,';
  return 'Good Evening,';
}

/// Slide-up + fade entrance used for the first dashboard blocks.
/// Waits until the post-login loading animation starts flying the body in.
class _Reveal extends StatefulWidget {
  const _Reveal(this.index, {required this.child});
  final int index;
  final Widget child;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  void _maybeStart() {
    if (IntroGate.stage.value >= 1 && _c.value == 0 && !_c.isAnimating) _c.forward();
  }

  @override
  void initState() {
    super.initState();
    IntroGate.stage.addListener(_maybeStart);
    _maybeStart();
  }

  @override
  void dispose() {
    IntroGate.stage.removeListener(_maybeStart);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = (0.15 + widget.index * 0.12).clamp(0.0, 0.7);
    final curve = Interval(start, math.min(start + 0.45, 1.0), curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final t = curve.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 28 * (1 - t)), child: child),
        );
      },
    );
  }
}

class _Header extends StatefulWidget {
  const _Header({required this.name});
  final String name;

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> with TickerProviderStateMixin {
  late final AnimationController _in =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

  /// true when we arrive from the post-login loading animation: the body is
  /// then already fully drawn and simply appears where the flying body lands.
  late final bool _fromIntro;

  void _onStage() {
    if (IntroGate.stage.value >= 1 && _in.value == 0 && !_in.isAnimating) _in.forward();
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _fromIntro = IntroGate.stage.value < 2;
    IntroGate.stage.addListener(_onStage);
    if (IntroGate.stage.value >= 1) _in.forward();
  }

  @override
  void dispose() {
    IntroGate.stage.removeListener(_onStage);
    _in.dispose();
    _pulse.dispose();
    super.dispose();
  }

  double _w(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      c.transform(((_in.value - a) / (b - a)).clamp(0.0, 1.0));

  Widget _slide(double a, double b, Widget child) {
    final t = _w(a, b);
    return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_in, _pulse]),
      builder: (context, _) {
        final media = MediaQuery.of(context);
        final top = media.padding.top;
        final rect = GlanceBody.headerRect(media.size, top);
        final landed = IntroGate.stage.value >= 2;

        // body: either "already landed" (from the loading screen) or draws itself
        final bodyOpacity = _fromIntro ? (landed ? 1.0 : 0.0) : _w(0.0, 0.3);
        final bodyDraw = _fromIntro ? 1.0 : _w(0.05, 0.75, Curves.easeInOut);
        final bodyFill = _fromIntro ? 1.0 : _w(0.5, 1.0);
        final bodySpots = _fromIntro ? 1.0 : _w(0.7, 1.0);

        // waving hand, settles as the entrance finishes
        final wave = math.sin(_in.value * math.pi * 7) * 0.35 * (1 - _in.value);

        return Container(
          width: double.infinity,
          height: top + GlanceBody.headerHeight,
          decoration: const BoxDecoration(
            gradient: AppColors.headerGradient,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
          ),
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: Opacity(
                  opacity: bodyOpacity,
                  child: CustomPaint(
                    painter: GlanceBodyPainter(
                      draw: bodyDraw,
                      fill: bodyFill,
                      spots: bodySpots,
                      pulse: Curves.easeInOut.transform(_pulse.value),
                      line: const Color(0xFF8CC4F5),
                      glow: const Color(0xFF4DA3FF),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, top + 16, 128, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _slide(0.0, 0.45, Text(_greeting(),
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.1))),
                      const SizedBox(height: 2),
                      _slide(
                        0.12,
                        0.57,
                        Row(
                          children: [
                            Flexible(
                              child: Text(widget.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.15)),
                            ),
                            const SizedBox(width: 6),
                            Transform.rotate(
                              angle: wave,
                              alignment: Alignment.bottomRight,
                              child: const Text('\u{1F44B}', style: TextStyle(fontSize: 22)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      _slide(0.28, 0.75, const Text('Early screening, better care.\nLet\'s take a look today.',
                          style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.35))),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: AppColors.buttonGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: AppColors.primaryDeep.withAlpha(60), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: const Row(
            children: [
              CircleAvatar(radius: 26, backgroundColor: Colors.white24, child: Icon(Icons.add_a_photo_rounded, color: Colors.white, size: 26)),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('New Screening', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                    SizedBox(height: 4),
                    Text('Register patient, then capture the body surfaces', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: Colors.white70, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon, this.color = AppColors.primary});
  final String label, value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: _card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary));
}

class _Tile extends StatelessWidget {
  const _Tile({required this.title, required this.subtitle, required this.leading, required this.trailing, required this.onTap});
  final String title, subtitle;
  final IconData leading;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: _card(),
            child: Row(
              children: [
                CircleAvatar(backgroundColor: AppColors.mist, child: Icon(leading, color: AppColors.primary)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
