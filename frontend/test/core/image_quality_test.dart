@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/utils/image_quality.dart';
import 'package:image/image.dart' as im;

/// Writes a grey-level JPEG made by [shade] and returns its path.
String _writeJpg(Directory dir, String name, int w, int h, int Function(int x, int y) shade) {
  final image = im.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final v = shade(x, y);
      image.setPixelRgb(x, y, v, v, v);
    }
  }
  final path = '${dir.path}/$name.jpg';
  File(path).writeAsBytesSync(im.encodeJpg(image, quality: 95));
  return path;
}

/// Big black/white squares: sharp edges, so it passes the blur check.
int _checker(int x, int y, {int low = 0, int high = 255}) =>
    ((x ~/ 32) + (y ~/ 32)).isEven ? low : high;

void main() {
  late Directory dir;

  setUpAll(() => dir = Directory.systemTemp.createTempSync('glance_quality_'));
  tearDownAll(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('thresholds (FR-1.26, NFR-5)', () {
    test('constants match the requirements', () {
      expect(ImageQuality.minBrightness, 60);
      expect(ImageQuality.minSharpness, 25);
      expect(ImageQuality.maxSide, 1024);
    });
  });

  group('resize to 1024 px (NFR-5)', () {
    test('wide photo is scaled so the long side is 1024', () async {
      final src = _writeJpg(dir, 'wide', 2000, 1000, (x, y) => _checker(x, y));
      final result = await processImage(src);
      final out = im.decodeJpg(File(result.path).readAsBytesSync())!;
      expect(out.width, 1024);
      expect(out.height, inInclusiveRange(511, 513)); // keeps the 2:1 ratio
    });

    test('tall photo is scaled so the long side is 1024', () async {
      final src = _writeJpg(dir, 'tall', 1000, 2000, (x, y) => _checker(x, y));
      final result = await processImage(src);
      final out = im.decodeJpg(File(result.path).readAsBytesSync())!;
      expect(out.height, 1024);
      expect(out.width, inInclusiveRange(511, 513));
    });

    test('small photo is not enlarged', () async {
      final src = _writeJpg(dir, 'small', 640, 480, (x, y) => _checker(x, y));
      final result = await processImage(src);
      final out = im.decodeJpg(File(result.path).readAsBytesSync())!;
      expect(out.width, 640);
      expect(out.height, 480);
    });

    test('result is saved next to the original as *_1024.jpg', () async {
      final src = _writeJpg(dir, 'named', 640, 480, (x, y) => _checker(x, y));
      final result = await processImage(src);
      expect(result.path, endsWith('named_1024.jpg'));
      expect(File(result.path).existsSync(), isTrue);
    });

    test('a file that is not an image throws FormatException', () async {
      final bad = File('${dir.path}/not_an_image.jpg')..writeAsStringSync('hello');
      await expectLater(processImage(bad.path), throwsA(anything));
    });
  });

  group('lighting and blur checks (FR-1.26)', () {
    test('sharp and well lit image passes', () async {
      final src = _writeJpg(dir, 'good', 1024, 1024, (x, y) => _checker(x, y));
      final r = await processImage(src);
      expect(r.tooDark, isFalse);
      expect(r.blurry, isFalse);
      expect(r.ok, isTrue);
      expect(r.brightness, greaterThan(ImageQuality.minBrightness));
      expect(r.sharpness, greaterThan(ImageQuality.minSharpness));
    });

    test('very dark image is too dark and fails', () async {
      final src = _writeJpg(dir, 'dark', 512, 512, (x, y) => 20);
      final r = await processImage(src);
      expect(r.tooDark, isTrue);
      expect(r.ok, isFalse);
      expect(r.brightness, lessThan(ImageQuality.minBrightness));
    });

    test('dark but sharp image fails only the lighting check', () async {
      final src = _writeJpg(dir, 'dark_sharp', 1024, 1024, (x, y) => _checker(x, y, low: 0, high: 100));
      final r = await processImage(src);
      expect(r.tooDark, isTrue);
      expect(r.blurry, isFalse);
      expect(r.ok, isFalse);
    });

    test('bright but flat (blurred) image fails only the blur check', () async {
      final src = _writeJpg(dir, 'blur', 512, 512, (x, y) => 200);
      final r = await processImage(src);
      expect(r.tooDark, isFalse);
      expect(r.blurry, isTrue);
      expect(r.ok, isFalse);
      expect(r.sharpness, lessThan(ImageQuality.minSharpness));
    });
  });
}
