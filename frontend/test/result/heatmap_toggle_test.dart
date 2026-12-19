// Heatmap On/Off: starts Off, clinician can turn it On and then Off again.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/widgets/heatmap_viewer.dart';

import '../helpers/fake_dio.dart';

// 1x1 transparent PNG
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

void main() {
  testWidgets('heatmap starts Off, turns On, then Off again', (tester) async {
    final api = ResultRemoteDataSource(dio: fakeDio((o) => (status: 200, body: _png)));
    const h = HeatmapModel(heatmapId: 'h1', imageId: 'i1', surfaceType: 'conjunctiva', contribution: 1);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: HeatmapViewer(heatmap: h, api: api))),
    ));
    await tester.pumpAndSettle();

    // Off by default: no heatmap image, a hint instead.
    expect(find.byType(Image), findsNothing);
    expect(find.text('Heatmap off. Tap On to show it.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('heatmap-on')));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Heatmap off. Tap On to show it.'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('heatmap-off')));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.text('Heatmap off. Tap On to show it.'), findsOneWidget);
  });
}
