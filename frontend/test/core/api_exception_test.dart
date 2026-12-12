// Every error the app shows must be plain language (never codes, field names or raw server text).
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/network/api_exception.dart';

DioException _err(int status, Object? data, {Map<String, List<String>>? headers}) {
  final ro = RequestOptions(path: '/x');
  return DioException(
    requestOptions: ro,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: ro, statusCode: status, data: data, headers: Headers.fromMap(headers ?? {})),
  );
}

/// Nothing technical may reach the screen.
void _plain(String m) {
  expect(m, isNot(matches(RegExp(r'HTTP|\b[45]\d\d\b|_|Exception|\{|\}|\[|http|null|Value error'))), reason: m);
  expect(m.trim(), isNotEmpty);
}

void main() {
  test('login: wrong password', () {
    final e = toApiException(_err(401, {'detail': 'Invalid email or password.'}));
    expect(e.message, FriendlyErrors.wrongLogin);
    expect(e.statusCode, 401);
    expect(e.serverText, 'Invalid email or password.');
  });

  test('wrong / expired codes', () {
    for (final raw in ['Incorrect 6-digit verification code.', 'Password reset code expired or invalid. Request a new code.']) {
      expect(toApiException(_err(400, {'detail': raw})).message, FriendlyErrors.wrongCode);
    }
  });

  test('unknown server text is never shown as is', () {
    final e = toApiException(_err(400, {'detail': 'psycopg2.errors.UniqueViolation: duplicate key value'}));
    _plain(e.message);
    expect(e.serverText, contains('UniqueViolation'));
  });

  test('surface rejection keeps the structured details, message stays short', () {
    final e = toApiException(_err(422, {
      'detail': {
        'message': "Expected 'palm' image, but detected 'nail' (91.0% confidence).",
        'expected_surface': 'palm',
        'detected_surface': 'nail',
        'confidence': 0.91,
        'threshold': 0.75,
      }
    }));
    expect(e.message, 'Invalid picture. Please retake.');
    expect(e.details!['detected_surface'], 'nail');
  });

  test('FastAPI field errors become plain sentences per field', () {
    final e = toApiException(_err(422, {
      'detail': [
        {'loc': ['body', 'email'], 'msg': 'value is not a valid email address'},
        {'loc': ['body', 'password'], 'msg': 'Value error, Password must contain at least one number.'},
      ]
    }));
    expect(e.message, contains('Please enter a valid email address.'));
    expect(e.message, contains(FriendlyErrors.weakPassword));
    expect(e.details, isNull);
    _plain(e.message);
  });

  test('423 lockout exposes retry seconds', () {
    final e = toApiException(_err(423, {
      'detail': 'Account temporarily locked due to 3 failed attempts. Try again in 120 seconds.'
    }));
    expect(e.statusCode, 423);
    expect(e.retryAfterSeconds, 120);
    _plain(e.message);
  });

  test('429 keeps the wait time in words', () {
    final e = toApiException(_err(429, {'detail': 'Please wait 42 seconds before requesting a new code.'}));
    expect(e.message, 'Please wait 42 seconds before asking for a new code.');
    final h = toApiException(_err(429, {'detail': 'Slow down'}, headers: {'retry-after': ['42']}));
    expect(h.retryAfterSeconds, 42);
  });

  test('status codes without text still read well', () {
    for (final s in [400, 401, 403, 404, 409, 413, 422, 429, 500, 502, 503, 504]) {
      _plain(toApiException(_err(s, {})).message);
    }
    expect(toApiException(_err(503, {})).message, FriendlyErrors.serverAsleep);
    expect(toApiException(_err(500, '<html>Internal Server Error</html>')).message, FriendlyErrors.serverError);
  });

  test('no internet / timeout / server unreachable', () {
    final ro = RequestOptions(path: '/x');
    expect(
      toApiException(DioException(requestOptions: ro, type: DioExceptionType.connectionError, error: const SocketException('x'))).message,
      FriendlyErrors.noInternet,
    );
    expect(
      toApiException(DioException(requestOptions: ro, type: DioExceptionType.receiveTimeout)).message,
      FriendlyErrors.serverAsleep,
    );
    expect(FriendlyErrors.of(const SocketException('x')), FriendlyErrors.noInternet);
    expect(FriendlyErrors.of(StateError('boom')), FriendlyErrors.generic);
  });

  test('every backend message we know maps to plain text', () {
    const backend = [
      'Email is already registered.', 'Email not verified. Please verify your 6-digit code first.',
      'Too many invalid attempts. Request a new code.', 'Current password is incorrect.',
      'New password must be different from current password.', 'Patient not found.',
      'Assessment not found.', 'Capture at least one surface image before running AI analysis.',
      'A clinical comment of at least 10 characters is required when rejecting AI results.',
      'PDF report can only be generated after AI screening analysis is completed.',
      'Photos can only be deleted before the session is submitted for analysis.',
      'We could not send the e-mail right now. Please try again in a few minutes.',
      'Invalid or expired Google ID token.', 'Session expired, please log in again.',
    ];
    for (final raw in backend) {
      final m = friendlyFromServerText(raw);
      expect(m, isNotNull, reason: raw);
      _plain(m!);
    }
  });
}
