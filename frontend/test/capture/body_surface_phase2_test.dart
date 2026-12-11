// FR-1.21 surface list, Phase 2 scope (Task 4) and FR-1.27..1.29 submission rules.
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/assessment/data/models/assessment_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';

ScreeningSession _session() => ScreeningSession(id: 'A7K9P2', name: 'Ali', age: 40, sex: 'Male');

void main() {
  test('all five FR-1.21 surfaces still exist (backend + history need them)', () {
    expect(BodySurface.values.length, 5);
  });

  test('surface_type strings match the backend exactly', () {
    expect(BodySurface.values.map(surfaceApiValue).toList(),
        ['oral_cavity', 'fingernails', 'conjunctiva', 'tongue', 'palm']);
    for (final s in BodySurface.values) {
      expect(bodySurfaceFromApi(surfaceApiValue(s)), s);
    }
    expect(bodySurfaceFromApi('nail'), isNull); // validator class != surface_type
  });

  test('Phase 2: only Nail, Conjunctiva and Oral are active', () {
    expect(BodySurface.active, [BodySurface.oral, BodySurface.nails, BodySurface.conjunctiva]);
    expect(BodySurface.comingSoon, [BodySurface.tongue, BodySurface.palm]);
  });

  test('Phase 2 titles are exactly "Surface 1/2 — Coming Soon"', () {
    expect(BodySurface.tongue.displayTitle, 'Surface 1 — Coming Soon');
    expect(BodySurface.palm.displayTitle, 'Surface 2 — Coming Soon');
    expect(BodySurface.nails.displayTitle, 'Nails');
  });

  test('FR-1.23.1: fingernail instructions ask for one single nail', () {
    expect(BodySurface.nails.instruction.toLowerCase(), contains('one fingernail'));
    expect(BodySurface.nails.instruction.toLowerCase(), contains('plain background'));
  });

  group('submission rules (Table 3.23)', () {
    test('TC2: 0 surfaces = nothing captured', () {
      final s = _session();
      expect(s.capturedCount, 0);
      expect(s.isComplete, isFalse);
    });

    test('TC3/TC4: fewer surfaces -> incomplete, missing list drives the prompt', () {
      final s = _session()..images[BodySurface.nails] = '/tmp/n.jpg';
      expect(s.isComplete, isFalse);
      expect(s.missingSurfaces, [BodySurface.oral, BodySurface.conjunctiva]);
    });

    test('TC1: all ACTIVE surfaces = complete (Phase 2 ones never count as missing)', () {
      final s = _session();
      for (final b in BodySurface.active) {
        s.images[b] = '/tmp/${b.name}.jpg';
      }
      expect(s.isComplete, isTrue);
      expect(s.missingSurfaces, isEmpty);
    });
  });
}
