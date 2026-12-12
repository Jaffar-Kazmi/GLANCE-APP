// Option A (/validate-surface) and Option B (upload + 422) wire format.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/assessment/data/datasources/remote/assessment_remote_datasource.dart';
import 'package:glance_app/features/capture/data/datasources/remote/surface_validation_remote_datasource.dart';
import 'package:glance_app/features/capture/data/models/surface_validation_model.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';

import '../helpers/fake_dio.dart';

void main() {
  late String photo;

  setUpAll(() async {
    final dir = await Directory.systemTemp.createTemp('glance_test');
    photo = '${dir.path}/photo.jpg';
    await File(photo).writeAsBytes(List<int>.filled(64, 7));
  });

  group('Option A: POST /assessments/validate-surface', () {
    test('sends surface_type + file and parses is_valid=false', () async {
      final adapters = <FakeAdapter>[];
      final dio = fakeDio(
        (o) => (status: 200, body: {'is_valid': false, 'reason': 'Detected palm', 'confidence': 0.9}),
        capture: adapters,
      );
      final r = await SurfaceValidationRemoteDataSource(dio: dio)
          .validate(surface: BodySurface.nails, filePath: photo);
      final call = adapters.single.calls.single;
      expect(call.options.method, 'POST');
      expect(call.options.path, '/assessments/validate-surface');
      expect(formField(call, 'surface_type'), 'fingernails');
      expect(r.isValid, isFalse);
      expect(r.reason, 'Detected palm');
    });

    test('a 422 answer from the pre-check is turned into a rejection', () async {
      final dio = fakeDio((o) => (
            status: 422,
            body: {
              'detail': {'message': 'Not an oral cavity', 'detected_surface': 'other', 'confidence': 0.5}
            }
          ));
      final r = await SurfaceValidationRemoteDataSource(dio: dio)
          .validate(surface: BodySurface.oral, filePath: photo);
      expect(r.isValid, isFalse);
      expect(r.detectedSurface, 'other');
    });

    test('a 500 is thrown (caller falls back to upload-time validation)', () async {
      final dio = fakeDio((o) => (status: 500, body: {'detail': 'boom'}));
      expect(
        SurfaceValidationRemoteDataSource(dio: dio).validate(surface: BodySurface.oral, filePath: photo),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('Option B: POST /assessments/{id}/images', () {
    test('defaults to skip_validation=false and sends all fields', () async {
      final adapters = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 201, body: {'image_id': 'i1'}), capture: adapters);
      await AssessmentRemoteDataSource(dio: dio).uploadImage(
        assessmentId: 'a1',
        surface: BodySurface.conjunctiva,
        filePath: photo,
        lightingScore: 0.6,
        blurScore: 80,
        qualityPassed: true,
      );
      final c = adapters.single.calls.single;
      expect(c.options.path, '/assessments/a1/images');
      expect(formField(c, 'surface_type'), 'conjunctiva');
      expect(formField(c, 'skip_validation'), 'false');
      expect(formField(c, 'quality_passed'), 'true');
      expect(formField(c, 'lighting_score'), '0.6');
    });

    test('skip_validation=true only when asked (photo passed the pre-check)', () async {
      final adapters = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 201, body: {}), capture: adapters);
      await AssessmentRemoteDataSource(dio: dio).uploadImage(
        assessmentId: 'a1',
        surface: BodySurface.oral,
        filePath: photo,
        lightingScore: 0.6,
        blurScore: 80,
        qualityPassed: true,
        skipValidation: true,
      );
      expect(formField(adapters.single.calls.single, 'skip_validation'), 'true');
    });

    test('HTTP 422 (fingernails into palm) surfaces the validator metadata', () async {
      final dio = fakeDio((o) => (
            status: 422,
            body: {
              'detail': {
                'message': 'Wrong surface: expected palm, detected nail',
                'expected_surface': 'palm',
                'detected_surface': 'nail',
                'confidence': 0.95,
                'threshold': 0.75,
              }
            }
          ));
      try {
        await AssessmentRemoteDataSource(dio: dio).uploadImage(
          assessmentId: 'a1',
          surface: BodySurface.palm,
          filePath: photo,
          lightingScore: 0.6,
          blurScore: 80,
          qualityPassed: true,
        );
        fail('expected a rejection');
      } on ApiException catch (e) {
        final r = SurfaceValidationResult.fromRejection(e)!;
        expect(r.expectedSurface, 'palm');
        expect(r.detectedSurface, 'nail');
        expect(r.userMessage, 'Invalid picture. Expected Palm.');
      }
    });

    test('FR-1.25: delete photo calls DELETE /assessments/{id}/images/{surface}', () async {
      final adapters = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 204, body: null), capture: adapters);
      await AssessmentRemoteDataSource(dio: dio).deleteImage(assessmentId: 'a1', surface: BodySurface.nails);
      final c = adapters.single.calls.single;
      expect(c.options.method, 'DELETE');
      expect(c.options.path, '/assessments/a1/images/fingernails');
    });
  });
}
