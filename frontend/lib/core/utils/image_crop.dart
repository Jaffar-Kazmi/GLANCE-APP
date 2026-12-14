import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:image/image.dart' as im;

/// Crops a camera photo to the area that was inside the on-screen outline.
///
/// The preview is drawn with BoxFit.cover inside a view of [viewWidth] x
/// [viewHeight]. The region (left, top, right, bottom) is in that view's
/// coordinates. This maps it to the real photo pixels and cuts it out, so only
/// the body part is kept (not the whole face or background).
Future<String> cropImageToViewRegion({
  required String path,
  required double viewWidth,
  required double viewHeight,
  required double left,
  required double top,
  required double right,
  required double bottom,
  double? previewAspect,
}) {
  return Isolate.run(
    () => _crop(path, viewWidth, viewHeight, left, top, right, bottom,
        previewAspect: previewAspect),
  );
}

/// Crops using fractions (0.0 to 1.0) of the photo. Used by the gallery
/// "adjust photo" screen.
Future<String> cropImageToFraction({
  required String path,
  required double left,
  required double top,
  required double right,
  required double bottom,
}) {
  return Isolate.run(() => _crop(path, 0, 0, left, top, right, bottom));
}

/// If [vw] and [vh] are > 0 the numbers are view coordinates (BoxFit.cover),
/// otherwise they are fractions of the photo.
String _crop(
  String srcPath,
  double vw,
  double vh,
  double l,
  double t,
  double r,
  double b, {
  double? previewAspect,
}) {
  final bytes = File(srcPath).readAsBytesSync();
  var image = im.decodeImage(bytes);
  if (image == null) throw const FormatException('Unsupported image');
  image = im.bakeOrientation(image);

  // Many Android phones save a 4:3 photo while the live preview is 16:9 (or
  // the other way round). The preview only shows the centre of the photo,
  // so first cut the photo to the preview's shape; otherwise the outline
  // would map to the wrong place and too much background would be kept.
  final pa = previewAspect;
  if (vw > 0 && vh > 0 && pa != null && pa > 0) {
    final ia = image.width / image.height;
    if ((ia - pa).abs() / pa > 0.02) {
      if (ia > pa) {
        final nw = (image.height * pa).round();
        image = im.copyCrop(image,
            x: (image.width - nw) ~/ 2, y: 0, width: nw, height: image.height);
      } else {
        final nh = (image.width / pa).round();
        image = im.copyCrop(image,
            x: 0, y: (image.height - nh) ~/ 2, width: image.width, height: nh);
      }
    }
  }

  final double w = image.width.toDouble();
  final double h = image.height.toDouble();

  double fl, ft, fr, fb;
  if (vw > 0 && vh > 0) {
    final double scale = math.max(vw / w, vh / h);
    final double dispW = w * scale;
    final double dispH = h * scale;
    final double offX = (vw - dispW) / 2;
    final double offY = (vh - dispH) / 2;
    fl = (l - offX) / dispW;
    ft = (t - offY) / dispH;
    fr = (r - offX) / dispW;
    fb = (b - offY) / dispH;
  } else {
    fl = l;
    ft = t;
    fr = r;
    fb = b;
  }

  fl = math.max(0.0, math.min(1.0, fl));
  ft = math.max(0.0, math.min(1.0, ft));
  fr = math.max(0.0, math.min(1.0, fr));
  fb = math.max(0.0, math.min(1.0, fb));

  final int x = math.min(image.width - 1, (fl * w).round());
  final int y = math.min(image.height - 1, (ft * h).round());
  final int cw = math.max(1, math.min(image.width - x, ((fr - fl) * w).round()));
  final int ch = math.max(1, math.min(image.height - y, ((fb - ft) * h).round()));

  final cropped = im.copyCrop(image, x: x, y: y, width: cw, height: ch);
  // Pixels are already upright: drop the EXIF orientation so viewers do not
  // rotate the crop a second time.
  cropped.exif.imageIfd.orientation = null;

  final dot = srcPath.lastIndexOf('.');
  final base = dot > 0 ? srcPath.substring(0, dot) : srcPath;
  final out = '${base}_crop.jpg';
  File(out).writeAsBytesSync(im.encodeJpg(cropped, quality: 92));
  return out;
}
