// Task 3: backend surface validator (Option A pre-check, Option B 422 on upload).
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/capture/data/models/surface_validation_model.dart';

void main() {
  group('SurfaceValidationResult.fromJson (validate-surface 200 body)', () {
    test('valid photo', () {
      final r = SurfaceValidationResult.fromJson({'is_valid': true, 'detected_surface': 'nail', 'confidence': 0.93});
      expect(r.isValid, isTrue);
      expect(r.lowConfidence, isFalse);
    });

    test('is_valid=false carries the reason to show on screen', () {
      final r = SurfaceValidationResult.fromJson({
        'is_valid': false,
        'reason': 'Detected palm instead of fingernails',
        'expected_surface': 'fingernails',
        'detected_surface': 'palm',
        'confidence': 0.88,
        'threshold': 0.75,
      });
      expect(r.isValid, isFalse);
      expect(r.userMessage, startsWith('Detected palm instead of fingernails.'));
      expect(r.userMessage, contains('confidence 88%, required 75%'));
      expect(r.userMessage, endsWith('Please recapture this surface.'));
    });

    test('nested "validation" object and alternate keys are accepted', () {
      final r = SurfaceValidationResult.fromJson({
        'validation': {'is_valid': false, 'message': 'Not an eye', 'predicted_class': 'other', 'detected_confidence': '0.4'},
      });
      expect(r.isValid, isFalse);
      expect(r.detectedSurface, 'other');
      expect(r.confidence, closeTo(0.4, 1e-9));
      expect(r.lowConfidence, isTrue); // 0.40 < default 0.75
    });

    test('missing is_valid is treated as NOT valid (fail closed)', () {
      expect(SurfaceValidationResult.fromJson({}).isValid, isFalse);
    });

    test('message without a reason: "other" object', () {
      final r = SurfaceValidationResult.fromJson({'is_valid': false, 'detected_surface': 'other'});
      expect(r.userMessage, contains('No clinical body surface'));
    });

    test('message without a reason: wrong body part', () {
      final r = SurfaceValidationResult.fromJson(
          {'is_valid': false, 'detected_surface': 'nail', 'expected_surface': 'palm'});
      expect(r.userMessage, contains('This looks like a fingernail, not a palm.'));
    });
  });

  group('SurfaceValidationResult.fromRejection (upload HTTP 422)', () {
    test('wrong body part: fingernails uploaded into palm', () {
      final e = ApiException('Image does not match the selected surface', statusCode: 422, details: {
        'message': 'Image does not match the selected surface',
        'expected_surface': 'palm',
        'detected_surface': 'nail',
        'confidence': 0.97,
        'threshold': 0.75,
      });
      final r = SurfaceValidationResult.fromRejection(e)!;
      expect(r.isValid, isFalse);
      expect(r.expectedSurface, 'palm');
      expect(r.detectedSurface, 'nail');
      expect(r.threshold, 0.75);
    });

    test('low confidence (< 0.75) is a rejection', () {
      final e = ApiException('Low confidence', statusCode: 422, details: {
        'message': 'Low confidence',
        'expected_surface': 'conjunctiva',
        'detected_surface': 'eye',
        'confidence': 0.61,
        'threshold': 0.75,
      });
      final r = SurfaceValidationResult.fromRejection(e)!;
      expect(r.lowConfidence, isTrue);
      expect(r.userMessage, contains('61%'));
    });

    test('a 422 that is a FastAPI field error (no detail map) is NOT a surface rejection', () {
      expect(SurfaceValidationResult.fromRejection(ApiException('field required', statusCode: 422)), isNull);
    });

    test('other status codes are never surface rejections', () {
      expect(
        SurfaceValidationResult.fromRejection(
            ApiException('x', statusCode: 400, details: {'message': 'x', 'confidence': 0.1})),
        isNull,
      );
    });

    test('a 422 is always a rejection even if the body says is_valid=true', () {
      final r = SurfaceValidationResult.fromRejection(
          ApiException('bad', statusCode: 422, details: {'is_valid': true, 'message': 'bad'}))!;
      expect(r.isValid, isFalse);
    });
  });
}
