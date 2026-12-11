import 'package:flutter/foundation.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';

/// The clinician's finished screenings, loaded from GET /v1/assessments.
/// Shared by the Home dashboard (stats + recent) and the History tab.
class HistoryStore extends ChangeNotifier {
  HistoryStore._();
  static final HistoryStore I = HistoryStore._();

  HistoryRemoteDataSource? _source;

  /// The real API by default. Tests can swap in a fake.
  HistoryRemoteDataSource get source => _source ??= HistoryRemoteDataSource();
  @visibleForTesting
  set source(HistoryRemoteDataSource value) => _source = value;

  /// Completed screenings, newest first.
  List<AssessmentSummaryModel> items = const [];
  bool loading = false;
  String? error;

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      items = await source.list();
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Could not load your screenings.';
    }
    loading = false;
    notifyListeners();
  }

  /// Called on logout / session end so the next clinician never sees old rows.
  void clear() {
    items = const [];
    error = null;
    loading = false;
    notifyListeners();
  }
}
