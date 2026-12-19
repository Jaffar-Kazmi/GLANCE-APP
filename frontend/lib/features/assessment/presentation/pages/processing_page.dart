import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';
import 'package:glance_app/features/result/data/models/screening_result_model.dart';
import 'package:glance_app/features/result/presentation/pages/results_page.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Runs the AI screening on the server (Phase 3 guide, Step 2):
///   1. POST /assessments/{id}/analyze   -> 202, status "analyzing"
///   2. poll GET /assessments/{id} every ~1.5 s until "completed" or "failed"
///   3. open the Results screen with the decrypted result
///
/// FR-1.30: once the server says "analyzing" the job runs on the server, so
/// the clinician may leave this screen (back button or "Continue in
/// background"). The result then arrives as a push notification (FR-1.18)
/// and in History.
class ProcessingPage extends StatefulWidget {
  const ProcessingPage({super.key, required this.session, this.api});
  final ScreeningSession session;

  /// Only for tests: a fake API.
  final ResultRemoteDataSource? api;

  @override
  State<ProcessingPage> createState() => _ProcessingPageState();
}

class _ProcessingPageState extends State<ProcessingPage> {
  static const _steps = [
    'Photos uploaded securely',
    'Starting AI analysis',
    'Analysing surfaces',
    'Preparing results',
  ];
  static const _pollEvery = Duration(milliseconds: 1500);
  // 5 minutes: the first photo after a quiet period waits for the GPU
  // container to start (Modal cold start).
  static const _giveUpAfter = Duration(minutes: 5);

  late final ResultRemoteDataSource _api = widget.api ?? ResultRemoteDataSource();

  int _step = 1; // photos are already on the server when we get here
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  /// True once the server accepted the job (status "analyzing").
  bool get _dispatched => _step >= 2 && _error == null;

  /// Leave while the server keeps working; go back to Home.
  void _leave() {
    DemoStore.I.finishDraft(widget.session); // no longer a draft on the server
    HistoryStore.I.refresh(); // shows the row as "analyzing" until it is done
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Analysis continues in the background. You will be notified when the result is ready.'),
      ));
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() => _error = message);
  }

  Future<void> _run() async {
    final id = widget.session.assessmentId;
    if (id == null) {
      _fail('This screening could not be started. Please start a new screening.');
      return;
    }
    setState(() {
      _error = null;
      _step = 1;
    });

    try {
      await _api.analyze(id); // HTTP 202
      if (!mounted) return;
      setState(() => _step = 2);

      final deadline = DateTime.now().add(_giveUpAfter);
      var failedPolls = 0;
      while (mounted) {
        await Future<void>.delayed(_pollEvery);
        if (!mounted) return;
        try {
          final detail = await _api.getDetail(id);
          failedPolls = 0;
          if (detail.isCompleted) {
            await _done(detail);
            return;
          }
          if (detail.isFailed) {
            _fail('The analysis could not be completed. Please try again.');
            return;
          }
        } on ApiException catch (e) {
          // A short network hiccup must not kill the run: allow 3 misses in a row.
          failedPolls++;
          if (failedPolls >= 3 || e.statusCode == 404) rethrow;
        }
        if (DateTime.now().isAfter(deadline)) {
          _fail('The analysis is taking too long. Please try again.');
          return;
        }
      }
    } on ApiException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('Something went wrong while analysing. Please try again.');
    }
  }

  Future<void> _done(AssessmentDetailModel detail) async {
    if (!mounted) return;
    setState(() => _step = _steps.length);
    DemoStore.I.finishDraft(widget.session);
    HistoryStore.I.refresh(); // new row for Home + History
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => ResultsPage(
          assessmentId: detail.assessmentId,
          session: widget.session,
          initial: detail,
          api: _api,
        ),
      ),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final failed = _error != null;
    return PopScope(
      // Before the job is accepted, back would drop the upload half way.
      // After that the server owns the job, so leaving is fine (FR-1.30).
      canPop: failed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _dispatched) _leave();
      },
      child: Scaffold(
        appBar: failed ? AppBar(backgroundColor: Colors.transparent) : null,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: failed ? _errorView() : _progressView(),
          ),
        ),
      ),
    );
  }

  Widget _errorView() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 56, color: AppColors.error),
          const SizedBox(height: 16),
          const Text('Analysis failed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, height: 1.4)),
          const SizedBox(height: 24),
          PrimaryButton(label: 'Try again', onPressed: _run),
          const SizedBox(height: 8),
          TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Back to photos')),
        ],
      );

  Widget _progressView() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 5, color: AppColors.primary)),
          const SizedBox(height: 28),
          const Text('Analysing...', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          for (var i = 0; i < _steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(i < _step ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 20, color: i < _step ? AppColors.riskLow : AppColors.textHint),
                  const SizedBox(width: 10),
                  Text(_steps[i], style: TextStyle(color: i < _step ? AppColors.textPrimary : AppColors.textSecondary)),
                ],
              ),
            ),
          if (_dispatched) ...[
            const SizedBox(height: 24),
            const Text(
              'You can leave this screen. The analysis keeps running and you will be notified when it is done.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              key: const Key('processing-leave'),
              onPressed: _leave,
              icon: const Icon(Icons.home_outlined),
              label: const Text('Continue in background'),
            ),
          ],
        ],
      );
}
