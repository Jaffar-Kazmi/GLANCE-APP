import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/profile/domain/entities/feedback_report.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_helpers.dart';

ScreeningSession _session({String id = 'A7K9P2', int surfaces = 3}) {
  final s = ScreeningSession(id: id, name: 'Ali Raza', age: 35, sex: 'Male');
  for (final b in BodySurface.values.take(surfaces)) {
    s.images[b] = '/tmp/${b.name}.jpg';
  }
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetDemoStore();
  });

  group('UC 17 update profile', () {
    test('saves name, phone, designation and institution', () {
      DemoStore.I.updateProfile(
        name: 'Dr Ayesha Khan',
        phone: '03001234567',
        designation: 'General Physician',
        institution: 'City Clinic',
      );
      expect(DemoStore.I.userName, 'Dr Ayesha Khan');
      expect(DemoStore.I.phone, '03001234567');
      expect(DemoStore.I.designation, 'General Physician');
      expect(DemoStore.I.institution, 'City Clinic');
    });

    test('phone can be saved empty (optional field)', () {
      DemoStore.I.updateProfile(name: 'Dr Ayesha Khan', phone: '', designation: '', institution: '');
      expect(DemoStore.I.phone, isEmpty);
    });

    test('setServerProfile stores the data that came from GET /me', () {
      DemoStore.I.setServerProfile(name: 'Dr Sara', email: 'sara@hospital.com', pushEnabled: false);
      expect(DemoStore.I.userName, 'Dr Sara');
      expect(DemoStore.I.userEmail, 'sara@hospital.com');
      expect(DemoStore.I.pushEnabled, isFalse);
    });
  });

  group('UC 18 change password', () {
    test('correct current password and a new one: password is changed', () {
      expect(DemoStore.I.changePassword('Glance@2026', 'Glance@2027'), isTrue);
      expect(DemoStore.I.password, 'Glance@2027');
    });

    test('wrong current password: not changed', () {
      expect(DemoStore.I.changePassword('Wrong@123', 'Glance@2027'), isFalse);
      expect(DemoStore.I.password, 'Glance@2026');
    });

    test('new password equal to the old one: not accepted', () {
      expect(DemoStore.I.changePassword('Glance@2026', 'Glance@2026'), isFalse);
      expect(DemoStore.I.password, 'Glance@2026');
    });
  });

  group('UC 9 fingerprint unlock flag', () {
    test('can be switched on and off', () {
      DemoStore.I.setBiometric(true);
      expect(DemoStore.I.biometricEnabled, isTrue);
      DemoStore.I.setBiometric(false);
      expect(DemoStore.I.biometricEnabled, isFalse);
    });

    test('is restored after an app restart', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{'biometric_enabled': true});
      await DemoStore.I.loadSavedPreferences();
      expect(DemoStore.I.biometricEnabled, isTrue);
    });

    test('defaults to off when nothing was saved', () async {
      DemoStore.I.biometricEnabled = true;
      await DemoStore.I.loadSavedPreferences();
      expect(DemoStore.I.biometricEnabled, isFalse);
    });
  });

  group('UC 20/21 delete account (30 day grace period)', () {
    test('request deactivates the account and sets a date 30 days ahead', () {
      expect(DemoStore.I.deletionRequestedAt, isNull);
      DemoStore.I.requestAccountDeletion();
      expect(DemoStore.I.deletionRequestedAt, isNotNull);
      final gap = DemoStore.I.deletionDate!.difference(DemoStore.I.deletionRequestedAt!);
      expect(gap, const Duration(days: 30));
    });

    test('logging in within 30 days cancels the deletion', () {
      DemoStore.I.requestAccountDeletion();
      expect(DemoStore.I.cancelPendingDeletion(), isTrue);
      expect(DemoStore.I.deletionRequestedAt, isNull);
      expect(DemoStore.I.deletionDate, isNull);
    });

    test('cancel does nothing when no deletion was requested', () {
      expect(DemoStore.I.cancelPendingDeletion(), isFalse);
    });
  });

  group('UC 44/45 feedback', () {
    test('newest report is first', () {
      DemoStore.I.addFeedback(FeedbackReport(kind: FeedbackKind.feedback, message: 'first one here'));
      DemoStore.I.addFeedback(FeedbackReport(kind: FeedbackKind.bug, message: 'second one here', screenshotPath: '/tmp/error.png'));
      expect(DemoStore.I.feedbackReports.length, 2);
      expect(DemoStore.I.feedbackReports.first.message, 'second one here');
      expect(DemoStore.I.feedbackReports.first.screenshotPath, '/tmp/error.png');
      expect(DemoStore.I.feedbackReports.last.screenshotPath, isNull);
    });
  });

  group('patient ids', () {
    test('peek does not use the id, next does', () {
      final first = DemoStore.I.peekNextPatientId();
      expect(DemoStore.I.peekNextPatientId(), first);
      expect(DemoStore.I.nextPatientId(), first);
      expect(DemoStore.I.peekNextPatientId(), isNot(first));
    });

    test('ids follow the PAT-#### pattern', () {
      expect(DemoStore.I.nextPatientId(), matches(RegExp(r'^PAT-\d{4}$')));
    });
  });

  group('screening session', () {
    test('capturedCount and isComplete follow the captured surfaces', () {
      final s = _session(surfaces: 0);
      expect(s.capturedCount, 0);
      expect(s.isComplete, isFalse);
      s.images[BodySurface.palm] = '/tmp/palm.jpg';
      expect(s.capturedCount, 1);
      expect(s.isComplete, isFalse);
      final full = _session(surfaces: 5);
      expect(full.capturedCount, 5);
      expect(full.isComplete, isTrue);
    });
  });

  group('drafts (FR-1.44)', () {
    test('save draft adds it once, newest first', () {
      final a = _session(id: 'AAAAAA');
      final b = _session(id: 'BBBBBB');
      DemoStore.I.saveDraft(a);
      DemoStore.I.saveDraft(b);
      DemoStore.I.saveDraft(b); // saving again must not duplicate
      expect(DemoStore.I.drafts, [b, a]);
    });

    test('delete draft removes it', () {
      final a = _session(id: 'AAAAAA');
      DemoStore.I.saveDraft(a);
      DemoStore.I.deleteDraft(a);
      expect(DemoStore.I.drafts, isEmpty);
    });
  });

  group('finishDraft (analysis done on the server)', () {
    test('removes the draft from the local list', () {
      final s = _session();
      DemoStore.I.saveDraft(s);
      DemoStore.I.finishDraft(s);
      expect(DemoStore.I.drafts, isEmpty);
    });

    test('does nothing for a session that was never a draft', () {
      var calls = 0;
      void listener() => calls++;
      DemoStore.I.addListener(listener);
      addTearDown(() => DemoStore.I.removeListener(listener));
      DemoStore.I.finishDraft(_session());
      expect(calls, 0);
    });
  });

  group('reset', () {
    test('clears drafts', () {
      DemoStore.I.saveDraft(_session(id: 'AAAAAA'));
      DemoStore.I.reset();
      expect(DemoStore.I.drafts, isEmpty);
    });
  });

  group('listeners', () {
    test('screens are told when the store changes', () {
      var calls = 0;
      void listener() => calls++;
      DemoStore.I.addListener(listener);
      addTearDown(() => DemoStore.I.removeListener(listener));
      DemoStore.I.updateProfile(name: 'Dr X', phone: '', designation: '', institution: '');
      DemoStore.I.saveDraft(_session());
      expect(calls, 2);
    });
  });
}
