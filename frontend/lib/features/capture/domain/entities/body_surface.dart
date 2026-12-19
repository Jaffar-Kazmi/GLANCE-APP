/// The 5 body surfaces in the GLANCE specification (FR-1.21).
/// Pure Dart: icons live in the presentation layer (see body_surface_icon.dart).
///
/// PHASE 2 NOTE: only [oral], [nails] and [conjunctiva] are active in this
/// release. [tongue] and [palm] stay in the enum (the backend, the history
/// records and the API mapping still know them), but the UI shows them as
/// blurred, non-interactive "Surface N — Coming Soon" cards. Flip
/// [isActive] to `true` to bring a surface back in Phase 2.
enum BodySurface {
  oral('Oral Cavity',
      'Open wide and show the inside of your mouth (gums and cheeks).',
      'Use bright, even light. Keep the camera 10-15 cm away.'),
  nails('Nail',
      'Hold the phone close so ONE nail fills the outline (not the whole finger).',
      'Remove nail polish. Single nail only, keep it still and in focus.'),
  conjunctiva('Eye (Conjunctiva)',
      'Gently pull the lower eyelid down and look up.',
      'Avoid flash. Make sure the inner eyelid is clearly visible.'),
  tongue('Tongue',
      'Stick your tongue out fully and keep it relaxed.',
      'Capture the top surface in natural light.',
      isActive: false,
      comingSoonTitle: 'Surface 1 — Coming Soon'),
  palm('Palm',
      'Open the hand and keep the palm facing the camera.',
      'Fingers together, palm flat, no shadows over it.',
      isActive: false,
      comingSoonTitle: 'Surface 2 — Coming Soon');

  const BodySurface(
    this.label,
    this.instruction,
    this.tip, {
    this.isActive = true,
    this.comingSoonTitle,
  });

  final String label;
  final String instruction;
  final String tip;

  /// false = reserved for Phase 2: shown blurred, cannot be captured.
  final bool isActive;

  /// Title shown instead of [label] while the surface is disabled.
  final String? comingSoonTitle;

  /// Title to display in the UI (Coming Soon label for Phase 2 surfaces).
  String get displayTitle => isActive ? label : (comingSoonTitle ?? '$label — Coming Soon');

  /// Surfaces the clinician can capture in this release, in display order.
  static List<BodySurface> get active =>
      values.where((s) => s.isActive).toList(growable: false);

  /// Surfaces reserved for Phase 2.
  static List<BodySurface> get comingSoon =>
      values.where((s) => !s.isActive).toList(growable: false);
}
