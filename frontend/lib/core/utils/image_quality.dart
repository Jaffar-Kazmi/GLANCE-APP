import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as im;

/// Tunable thresholds (FR-1.26). Adjust after testing on real photos.
class ImageQuality {
  static const double minBrightness = 60; // 0-255, mean luminance
  static const double minSharpness = 25; // variance of Laplacian (256px wide)
  static const int maxSide = 1024; // NFR-5
}

class QualityResult {
  const QualityResult({
    required this.path,
    required this.brightness,
    required this.sharpness,
    this.surfaceVerified = false,
  });

  /// Path of the processed (<= 1024px) JPEG.
  final String path;
  final double brightness;
  final double sharpness;

  /// true once THIS exact file passed `POST /assessments/validate-surface`
  /// (Option A). Only then may the upload send `skip_validation=true`.
  final bool surfaceVerified;

  /// Same photo, marked as having passed the server surface pre-check.
  QualityResult markSurfaceVerified() => QualityResult(
        path: path,
        brightness: brightness,
        sharpness: sharpness,
        surfaceVerified: true,
      );

  bool get tooDark => brightness < ImageQuality.minBrightness;
  bool get blurry => sharpness < ImageQuality.minSharpness;
  bool get ok => !tooDark && !blurry;
}

/// Resizes to max 1024px and runs blur + lighting checks, off the UI thread.
Future<QualityResult> processImage(String srcPath) => Isolate.run(() => _process(srcPath));

QualityResult _process(String srcPath) {
  final bytes = File(srcPath).readAsBytesSync();
  var image = im.decodeImage(bytes);
  if (image == null) throw const FormatException('Unsupported image');
  image = im.bakeOrientation(image);

  if (image.width > ImageQuality.maxSide || image.height > ImageQuality.maxSide) {
    image = image.width >= image.height
        ? im.copyResize(image, width: ImageQuality.maxSide, interpolation: im.Interpolation.linear)
        : im.copyResize(image, height: ImageQuality.maxSide, interpolation: im.Interpolation.linear);
  }

  // Quality metrics on a small copy (fast).
  final small = im.copyResize(image, width: 256, interpolation: im.Interpolation.average);
  final w = small.width, h = small.height;
  final lum = Float64List(w * h);
  var sum = 0.0;
  var i = 0;
  for (final p in small) {
    final l = p.luminance.toDouble();
    lum[i++] = l;
    sum += l;
  }
  final brightness = sum / (w * h);

  var lapSum = 0.0, lapSq = 0.0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final idx = y * w + x;
      final v = 4 * lum[idx] - lum[idx - 1] - lum[idx + 1] - lum[idx - w] - lum[idx + w];
      lapSum += v;
      lapSq += v * v;
      n++;
    }
  }
  final mean = lapSum / n;
  final sharpness = lapSq / n - mean * mean;

  final dot = srcPath.lastIndexOf('.');
  final base = dot > 0 ? srcPath.substring(0, dot) : srcPath;
  final out = '${base}_1024.jpg';
  File(out).writeAsBytesSync(im.encodeJpg(image, quality: 88));

  return QualityResult(path: out, brightness: brightness, sharpness: sharpness);
}
