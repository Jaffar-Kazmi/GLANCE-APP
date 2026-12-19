import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/utils/image_crop.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/pages/capture_camera_page.dart';
import 'package:glance_app/features/capture/presentation/widgets/surface_outline_painter.dart';
import 'package:image/image.dart' as im;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('crop'));
  tearDown(() => dir.deleteSync(recursive: true));

  String photo(int w, int h) {
    final p = '${dir.path}/p_${w}x$h.jpg';
    File(p).writeAsBytesSync(im.encodeJpg(im.Image(width: w, height: h)));
    return p;
  }

  for (final s in BodySurface.active) {
    test('${s.name}: photo is cut to the outline, not the whole frame', () async {
      const view = Size(400, 860);
      final region = s.cropRegion(view);
      // Phone saves 3:4 while the preview is 9:16.
      final out = await cropImageToViewRegion(
        path: photo(1200, 1600),
        viewWidth: view.width,
        viewHeight: view.height,
        left: region.left,
        top: region.top,
        right: region.right,
        bottom: region.bottom,
        previewAspect: 9 / 16,
      );
      final img = im.decodeJpg(File(out).readAsBytesSync())!;
      expect(img.width < 1200 * 0.95, isTrue);
      expect(img.width / img.height, closeTo(s.cropAspect, 0.05));
    });
  }

  testWidgets('review shows the photo clipped to the outline', (t) async {
    final p = photo(300, 240);
    await t.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 300,
          child: CroppedSurfacePreview(surface: BodySurface.oral, path: p),
        ),
      ),
    ));
    expect(find.byType(ClipPath), findsOneWidget);
    final size = t.getSize(find.byType(CroppedSurfacePreview));
    expect(size.width / size.height, closeTo(BodySurface.oral.cropAspect, 0.01));
  });
}
