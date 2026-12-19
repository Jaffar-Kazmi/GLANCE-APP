// FR-1.30: once the server has accepted the job ("analyzing"), the clinician
// may leave the Processing screen; the server keeps working.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/assessment/presentation/pages/processing_page.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/history/data/history_store.dart';
import 'package:glance_app/features/result/data/datasources/remote/result_remote_datasource.dart';

import '../helpers/fake_dio.dart';

void main() {
  testWidgets('"Continue in background" returns home while analysis runs', (tester) async {
    HistoryStore.I.source = HistoryRemoteDataSource(dio: fakeDio((o) => (status: 200, body: <dynamic>[])));
    final api = ResultRemoteDataSource(
      dio: fakeDio((o) => o.method == 'POST'
          ? (status: 202, body: {'assessment_id': 'a1', 'status': 'analyzing'})
          : (status: 200, body: {'assessment_id': 'a1', 'status': 'analyzing', 'patient_code': 'A7K9P2'})),
    );
    final session = ScreeningSession(id: 'A7K9P2', name: 'Ali', age: 40, sex: 'Male', assessmentId: 'a1');

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(ctx).push(
                MaterialPageRoute<void>(builder: (_) => ProcessingPage(session: session, api: api)),
              ),
              child: const Text('home'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Analysing...'), findsOneWidget);
    expect(find.byKey(const Key('processing-leave')), findsOneWidget);

    await tester.tap(find.byKey(const Key('processing-leave')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Analysing...'), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(find.textContaining('Analysis continues in the background'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the stopped poll loop and snackbar finish
  });
}
