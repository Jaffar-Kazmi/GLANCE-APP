import 'dart:io';

import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:path_provider/path_provider.dart';

/// FR-1.49: drafts live on the server (assessments in `draft` /
/// `images_uploaded`), so they survive an app restart or a new phone.
/// After login this rebuilds the "Continue drafts" list from the server and
/// downloads the photos already captured, so the clinician continues exactly
/// where they stopped.
class DraftSync {
  DraftSync({
    HistoryRemoteDataSource? history,
    ResultRemoteDataSource? result,
    Future<Directory> Function()? cacheDir,
    DemoStore? store,
  })  : _history = history ?? HistoryRemoteDataSource(),
        _result = result ?? ResultRemoteDataSource(),
        _cacheDir = cacheDir ?? getTemporaryDirectory,
        _store = store ?? DemoStore.I;

  final HistoryRemoteDataSource _history;
  final ResultRemoteDataSource _result;
  final Future<Directory> Function() _cacheDir;
  final DemoStore _store;

  static const _draftStatuses = {'draft', 'images_uploaded'};

  /// Returns how many drafts were added. One broken draft never stops the rest.
  Future<int> restore() async {
    final rows = await _history.list(onlyCompleted: false);
    final known = {for (final d in _store.drafts) d.assessmentId};
    final pending = rows
        .where((r) => _draftStatuses.contains(r.status) && !known.contains(r.assessmentId))
        .toList();
    if (pending.isEmpty) return 0;

    final dir = Directory('${(await _cacheDir()).path}/glance_drafts');
    await dir.create(recursive: true);

    var added = 0;
    // The list is newest first and saveDraft() puts each one on top: go oldest first.
    for (final row in pending.reversed) {
      try {
        final d = await _result.getDetail(row.assessmentId);
        final session = ScreeningSession(
          id: d.patientCode,
          name: d.patientName,
          age: d.patientAge,
          sex: d.patientSex,
          patientId: d.patientId,
          assessmentId: d.assessmentId,
          sessionCode: d.sessionCode,
          // Per-surface screenings store one photo: resume as that surface.
          surface: d.uploadedSurfaces.length == 1 ? d.uploadedSurfaces.keys.first : null,
        );
        for (final e in d.uploadedSurfaces.entries) {
          try {
            final bytes = await _result.originalImageBytes(e.value);
            if (bytes.isEmpty) continue;
            final file = File('${dir.path}/${d.assessmentId}_${e.key.name}.jpg');
            await file.writeAsBytes(bytes, flush: true);
            session.images[e.key] = file.path;
            session.uploaded.add(e.key);
          } catch (_) {
            // Photo unavailable: the surface simply shows as not captured yet.
          }
        }
        _store.saveDraft(session);
        added++;
      } catch (_) {
        // Skip this draft; it is still on the server and History can delete it.
      }
    }
    return added;
  }
}
