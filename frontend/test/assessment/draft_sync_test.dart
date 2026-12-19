// FR-1.49: drafts are rebuilt from the server after login, photos included.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/assessment/data/draft_sync.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';

import '../helpers/fake_dio.dart';

Map<String, dynamic> _row(String id, String status, String created) => {
      'assessment_id': id,
      'session_code': 'PAT-20261211-$id',
      'status': status,
      'patient_code': 'AB$id',
      'patient_name': 'Patient $id',
      'created_at': created,
    };

Map<String, dynamic> _detail(String id, List<Map<String, String>> uploaded) => {
      'assessment_id': id,
      'session_code': 'PAT-20261211-$id',
      'status': uploaded.isEmpty ? 'draft' : 'images_uploaded',
      'patient_id': 'p$id',
      'patient_code': 'AB$id',
      'patient_name': 'Patient $id',
      'patient_age': 40,
      'patient_sex': 'Female',
      'created_at': '2026-12-11T08:00:00Z',
      'uploaded_surfaces': uploaded,
    };

void main() {
  late Directory tmp;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('glance-drafts');
    DemoStore.I.drafts.clear();
  });

  test('only draft / images_uploaded rows become drafts, newest on top, photos downloaded', () async {
    final dio = fakeDio((o) {
      final p = o.path;
      if (p == '/assessments') {
        return (status: 200, body: [
          _row('003', 'images_uploaded', '2026-12-11T10:00:00Z'),
          _row('002', 'completed', '2026-12-11T09:00:00Z'),
          _row('001', 'draft', '2026-12-11T08:00:00Z'),
        ]);
      }
      if (p == '/assessments/003') {
        return (status: 200, body: _detail('003', [
          {'image_id': 'img-n', 'surface_type': 'fingernails', 'image_url': '/v1/images/img-n'},
          {'image_id': 'img-broken', 'surface_type': 'conjunctiva', 'image_url': '/v1/images/img-broken'},
        ]));
      }
      if (p == '/assessments/001') return (status: 200, body: _detail('001', []));
      if (p == '/images/img-n') return (status: 200, body: <int>[0xFF, 0xD8, 0xFF, 1, 2, 3]);
      return (status: 404, body: {'detail': 'Image not found.'});
    });

    final added = await DraftSync(
      history: HistoryRemoteDataSource(dio: dio),
      result: ResultRemoteDataSource(dio: dio),
      cacheDir: () async => tmp,
    ).restore();

    expect(added, 2);
    final drafts = DemoStore.I.drafts;
    expect(drafts.map((d) => d.assessmentId), ['003', '001']);
    final d = drafts.first;
    expect(d.id, 'AB003');
    expect(d.sex, 'Female');
    expect(d.uploaded, {BodySurface.nails});
    expect(File(d.images[BodySurface.nails]!).readAsBytesSync(), [0xFF, 0xD8, 0xFF, 1, 2, 3]);
    expect(d.images.containsKey(BodySurface.conjunctiva), isFalse, reason: 'missing photo = not captured');
  });

  test('running twice does not duplicate drafts', () async {
    final dio = fakeDio((o) => o.path == '/assessments'
        ? (status: 200, body: [_row('001', 'draft', '2026-12-11T08:00:00Z')])
        : (status: 200, body: _detail('001', [])));
    final sync = DraftSync(
      history: HistoryRemoteDataSource(dio: dio),
      result: ResultRemoteDataSource(dio: dio),
      cacheDir: () async => tmp,
    );
    expect(await sync.restore(), 1);
    expect(await sync.restore(), 0);
    expect(DemoStore.I.drafts, hasLength(1));
  });
}
