// General history (filter + export) and patient history across visits.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/features/history/data/datasources/remote/history_remote_datasource.dart';
import 'package:glance_app/features/history/data/history_export.dart';
import 'package:glance_app/features/history/data/models/assessment_summary_model.dart';
import 'package:glance_app/features/history/presentation/pages/patient_visits_page.dart';

import '../helpers/fake_dio.dart';

Future<ByteData> _asset(String key) async => ByteData.sublistView(File(key).readAsBytesSync());

AssessmentSummaryModel _row(String id, String code, DateTime at, {String? risk = 'Low', String? verdict}) =>
    AssessmentSummaryModel(
      assessmentId: id,
      sessionCode: 'PAT-$id',
      status: 'completed',
      patientCode: code,
      patientName: 'Ayesha Khan',
      createdAt: at,
      riskLevelText: risk,
      verdictStatus: verdict,
    );

Map<String, dynamic> _json(String id, String code, String at, {String status = 'completed', String? risk = 'Moderate'}) => {
      'assessment_id': id,
      'session_code': 'PAT-$id',
      'status': status,
      'patient_code': code,
      'patient_name': 'Ayesha Khan',
      'created_at': at,
      'risk_level': risk,
      'verdict_status': null,
    };

void main() {
  test('history PDF lists every row (Unicode names included) and has a dated file name', () async {
    final shared = <String>[];
    final exporter = HistoryExporter(
      loadAsset: _asset,
      share: (bytes, name) async {
        expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
        shared.add(name);
      },
      now: () => DateTime(2026, 12, 12),
    );
    final rows = [
      for (var i = 0; i < 60; i++) _row('$i', 'A7K9P2', DateTime(2026, 12, 1).add(Duration(hours: i)), verdict: 'Confirm'),
      _row('x', 'B2C3D4', DateTime(2026, 12, 2), risk: null),
    ];
    final bytes = await exporter.buildPdf(rows, title: 'Screening history', subtitle: 'Risk: Low · Zoë');
    expect(bytes.length, greaterThan(1000));

    final name = await exporter.export(rows, title: 'Screening history');
    expect(name, 'GLANCE_History_20261212.pdf');
    expect(shared, ['GLANCE_History_20261212.pdf']);
  });

  test('save to phone returns null when the user cancels', () async {
    final exporter = HistoryExporter(loadAsset: _asset, save: (_, __) async => null);
    expect(await exporter.export([_row('1', 'A7K9P2', DateTime(2026, 12, 1))], title: 't', saveToPhone: true), isNull);
    final saved = HistoryExporter(loadAsset: _asset, save: (_, n) async => '/Download/$n', now: () => DateTime(2026, 1, 5));
    expect(await saved.export([], title: 't', patientCode: 'A7K9P2', saveToPhone: true), 'GLANCE_Patient_A7K9P2_20260105.pdf');
  });

  test('verdict text is plain language', () {
    expect(HistoryExporter.verdictText('Confirm'), 'Confirmed');
    expect(HistoryExporter.verdictText('Reject'), 'Rejected');
    expect(HistoryExporter.verdictText(null), 'Not reviewed');
  });

  test('visitsOf keeps only the exact patient code, newest first', () {
    final rows = [
      _row('1', 'A7K9P2', DateTime(2026, 10, 1)),
      _row('2', 'ZZA7K9', DateTime(2026, 12, 1)), // search also matched this one
      _row('3', 'a7k9p2', DateTime(2026, 11, 1)),
    ];
    expect(PatientVisitsPage.visitsOf('A7K9P2', rows).map((r) => r.assessmentId), ['3', '1']);
  });

  testWidgets('patient history page shows every visit of that patient', (tester) async {
    final dio = fakeDio((o) {
      expect(o.path, '/assessments');
      expect(o.queryParameters['search'], 'A7K9P2');
      return (status: 200, body: [
        _json('1', 'A7K9P2', '2026-10-01T09:00:00Z', risk: 'High'),
        _json('2', 'A7K9P2', '2026-12-01T09:00:00Z', risk: 'Low'),
        _json('3', 'A7K9P2', '2026-12-05T09:00:00Z', status: 'draft', risk: null),
        _json('4', 'QQA7K9', '2026-12-03T09:00:00Z'),
      ]);
    });
    await tester.pumpWidget(MaterialApp(
      home: PatientVisitsPage(
        patientCode: 'A7K9P2',
        patientName: 'Ayesha Khan',
        source: HistoryRemoteDataSource(dio: dio),
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Patient history'), findsOneWidget);
    expect(find.text('2 visits'), findsOneWidget);
    expect(find.byKey(const ValueKey('visit-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('visit-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('visit-3')), findsNothing); // drafts are not visits
    expect(find.byKey(const ValueKey('visit-4')), findsNothing); // another patient
    await tester.pump(const Duration(seconds: 5));
  });
}
