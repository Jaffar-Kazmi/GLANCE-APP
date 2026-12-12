// FR-1.15 to FR-1.20, FR-1.54/1.55: profile calls now go to the server.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/features/auth/data/models/clinician_model.dart';
import 'package:glance_app/features/profile/data/datasources/remote/feedback_remote_datasource.dart';
import 'package:glance_app/features/profile/data/datasources/remote/profile_remote_datasource.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';

import '../helpers/fake_dio.dart';

Map<String, dynamic> _me({bool push = true, bool drafts = true}) => {
      'clinician_id': 'c1',
      'full_name': 'Dr Ayesha',
      'email': 'a@x.com',
      'email_verified': true,
      'phone': '+92 300 1234567',
      'designation': 'GP',
      'institution': 'Riphah',
      'push_enabled': push,
      'draft_reminders_enabled': drafts,
      'has_password': false,
      'status': 'active',
      'created_at': '2026-12-11T08:00:00Z',
    };

dynamic _json(FakeCall c) => c.body is String ? jsonDecode(c.body as String) : c.body;

void main() {
  test('ClinicianModel reads contact details, both toggles and has_password', () {
    final m = ClinicianModel.fromJson(_me(push: false, drafts: false));
    expect(m.phone, '+92 300 1234567');
    expect(m.designation, 'GP');
    expect(m.institution, 'Riphah');
    expect(m.pushEnabled, isFalse);
    expect(m.draftRemindersEnabled, isFalse);
    expect(m.hasPassword, isFalse);
  });

  test('ClinicianModel defaults for an older server (missing fields)', () {
    final m = ClinicianModel.fromJson({'clinician_id': 'c', 'full_name': 'X', 'email': 'e', 'email_verified': true, 'push_enabled': true});
    expect(m.draftRemindersEnabled, isTrue);
    expect(m.hasPassword, isTrue);
    expect(m.phone, '');
  });

  test('update profile PATCHes /me with only the given fields', () async {
    final a = <FakeAdapter>[];
    final dio = fakeDio((o) => (status: 200, body: _me()), capture: a);
    final me = await ProfileRemoteDataSource(dio: dio)
        .updateProfile(fullName: 'Dr Ayesha', phone: '', designation: 'GP', institution: 'Riphah');
    final c = a.single.calls.single;
    expect(c.options.method, 'PATCH');
    expect(c.options.path, '/me');
    expect(_json(c), {'full_name': 'Dr Ayesha', 'phone': '', 'designation': 'GP', 'institution': 'Riphah'});
    expect(me.fullName, 'Dr Ayesha');
  });

  test('notification toggles map to push_enabled / draft_reminders_enabled', () async {
    final a = <FakeAdapter>[];
    final dio = fakeDio((o) => (status: 200, body: _me(push: false)), capture: a);
    await ProfileRemoteDataSource(dio: dio).updateProfile(completionAlerts: false);
    await ProfileRemoteDataSource(dio: dio).updateProfile(draftReminders: true);
    expect(_json(a.single.calls[0]), {'push_enabled': false});
    expect(_json(a.single.calls[1]), {'draft_reminders_enabled': true});
  });

  test('change password posts current + new password', () async {
    final a = <FakeAdapter>[];
    final dio = fakeDio((o) => (status: 200, body: {'message': 'ok'}), capture: a);
    await ProfileRemoteDataSource(dio: dio).changePassword(currentPassword: 'Old!Pass1', newPassword: 'N3w!Pass');
    final c = a.single.calls.single;
    expect(c.options.path, '/auth/change-password');
    expect(_json(c), {'current_password': 'Old!Pass1', 'new_password': 'N3w!Pass'});
  });

  test('wrong current password surfaces the server message', () async {
    final dio = fakeDio((o) => (status: 400, body: {'detail': 'Current password is incorrect.'}));
    expect(
      () => ProfileRemoteDataSource(dio: dio).changePassword(currentPassword: 'x', newPassword: 'N3w!Pass'),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', 'Your current password is incorrect.')
          .having((e) => e.statusCode, 'status', 400)),
    );
  });

  test('account deletion sends DELETE /me with the password; Google-only sends none', () async {
    final a = <FakeAdapter>[];
    final dio = fakeDio((o) => (status: 200, body: {'message': 'ok'}), capture: a);
    await ProfileRemoteDataSource(dio: dio).requestAccountDeletion(password: 'Str0ng!Pass');
    await ProfileRemoteDataSource(dio: dio).requestAccountDeletion();
    expect(a.single.calls[0].options.method, 'DELETE');
    expect(a.single.calls[0].options.path, '/me');
    expect(_json(a.single.calls[0]), {'password': 'Str0ng!Pass'});
    expect(_json(a.single.calls[1]), isEmpty);
  });

  group('feedback', () {
    test('feedback is multipart with the message only', () async {
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 201, body: {}), capture: a);
      await FeedbackRemoteDataSource(dio: dio)
          .submit(FeedbackReport(kind: FeedbackKind.feedback, message: 'Great app, thanks'));
      final c = a.single.calls.single;
      expect(c.options.path, '/feedback');
      expect(formField(c, 'message'), 'Great app, thanks');
      expect((c.body as FormData).files, isEmpty);
    });

    test('bug report carries the prefix and the screenshot file', () async {
      final dir = await Directory.systemTemp.createTemp('glance');
      final shot = File('${dir.path}/s.png')..writeAsBytesSync([0x89, 0x50, 0x4E, 0x47]);
      final a = <FakeAdapter>[];
      final dio = fakeDio((o) => (status: 201, body: {}), capture: a);
      await FeedbackRemoteDataSource(dio: dio).submit(
          FeedbackReport(kind: FeedbackKind.bug, message: 'Crash on results', screenshotPath: shot.path));
      final c = a.single.calls.single;
      expect(formField(c, 'message'), '[Bug report] Crash on results');
      final files = (c.body as FormData).files;
      expect(files.single.key, 'screenshot');
      expect(files.single.value.filename, 'screenshot.png');
    });

    test('server error is an ApiException (no thank-you shown)', () async {
      final dio = fakeDio((o) => (status: 503, body: {'detail': 'down'}));
      expect(
        () => FeedbackRemoteDataSource(dio: dio)
            .submit(FeedbackReport(kind: FeedbackKind.feedback, message: 'Hello there team')),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
