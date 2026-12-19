import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:glance_app/core/network/server_reachability_interceptor.dart';

/// One clean error type for the whole UI: just show [message].
///
/// [message] is ALWAYS plain, human-readable text (no status codes, field
/// names, exception names or raw server text). The server's original text is
/// kept in [serverText] for code that needs to branch on it, never for display.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.retryAfterSeconds, this.details, this.serverText});

  final String message;
  final int? statusCode;

  /// The server's structured `detail` object, when it sent one (e.g. the
  /// HTTP 422 surface-validation rejection carries `expected_surface`,
  /// `detected_surface`, `confidence` and `threshold`). Null otherwise.
  final Map<String, dynamic>? details;

  /// Filled for HTTP 423 (account locked) / 429 when the server says how long.
  final int? retryAfterSeconds;

  /// The raw server text (for logic such as "is this about verification?").
  /// Never show it to the user.
  final String? serverText;

  @override
  String toString() => message;
}

/// Plain messages used across the app.
class FriendlyErrors {
  FriendlyErrors._();

  static const noInternet = 'No internet connection. Please check your connection and try again.';
  /// Our backend is down, asleep or unreachable while the internet works.
  static const serverDown = 'Our server is not available right now. Please try again later.';
  static const serverAsleep = serverDown;
  static const generic = 'Something went wrong. Please try again.';
  static const serverError = 'Something went wrong on our side. Please try again in a moment.';
  static const sessionEnded = 'Your session has ended. Please log in again.';
  static const wrongLogin = 'Incorrect email or password.';
  static const wrongCode = 'This code is wrong or has expired.';
  static const tooManyTries = 'Too many attempts. Please wait a moment and try again.';
  static const invalidDetails = 'Some details are not valid. Please check and try again.';
  static const weakPassword =
      'Password must be at least 8 characters with an uppercase letter, a lowercase letter, a number and a symbol.';

  /// Any error object -> a sentence safe to show.
  static String of(Object error) {
    if (error is ApiException) return error.message;
    if (error is DioException) return toApiException(error).message;
    if (error is ServerUnreachable) return serverDown;
    if (error is NoInternet) return noInternet;
    if (error is SocketException) return isConnectionRefused(error) ? serverDown : noInternet;
    if (error is TimeoutException) return serverDown;
    return generic;
  }
}

/// Known server messages -> plain text. First match wins (lower-case "contains").
const List<(String, String)> _known = [
  ('invalid email or password', FriendlyErrors.wrongLogin),
  ('account temporarily locked', 'Too many wrong passwords. Your account is locked for 2 minutes.'),
  ('email not verified', 'Please verify your email first. Enter the 6-digit code we sent you.'),
  ('email is already registered', 'An account with this email already exists. Please log in.'),
  ('email is already verified', 'Your email is already verified. Please log in.'),
  ('account not found', 'We could not find an account with this email.'),
  ('account inactive', FriendlyErrors.sessionEnded),
  ('session expired', FriendlyErrors.sessionEnded),
  ('too many invalid attempts', 'Too many wrong codes. Please request a new code.'),
  ('please wait', 'Please wait a minute before asking for a new code.'),
  ('incorrect 6-digit', FriendlyErrors.wrongCode),
  ('expired or invalid', FriendlyErrors.wrongCode),
  ('invalid or expired password reset', FriendlyErrors.wrongCode),
  ('current password is incorrect', 'Your current password is incorrect.'),
  ('incorrect password', 'Incorrect password.'),
  ('must be different from', 'Your new password must be different from your old password.'),
  ('uses google sign-in', 'You sign in with Google, so this account has no password to change.'),
  ('linked to a different google account', 'This email is already linked to another Google account.'),
  ('google account email is missing or unverified', 'Your Google account email is not verified.'),
  ('could not be verified', 'Google sign-in could not be verified. Please try again.'),
  ('google token audience', 'Google sign-in could not be verified. Please try again.'),
  ('invalid or expired google', 'Google sign-in could not be verified. Please try again.'),
  ('unable to reach google', 'Google sign-in is not reachable right now. Please try again.'),
  ('no pending google sign-in', 'Please start again with "Continue with Google".'),
  ('could not send the e-mail', 'We could not send the email right now. Please try again in a few minutes.'),
  ('patient consent', 'Please confirm the patient has given consent.'),
  ('patient not found', 'This patient was not found.'),
  ('assessment session not found', 'This screening was not found. It may have been deleted.'),
  ('assessment not found', 'This screening was not found. It may have been deleted.'),
  ('capture at least one', 'Please take at least one photo before analysis.'),
  ('analysis must complete', 'Please wait until the analysis is finished.'),
  ('clinical comment of at least', 'Please write a comment of at least 10 characters when rejecting.'),
  ('pdf report can only', 'The report is available once the analysis is finished.'),
  ('photos can only be deleted', 'Photos can only be deleted before the analysis starts.'),
  ('no photo stored', 'There is no photo for this surface.'),
  ('image file is empty', 'The photo is empty. Please take it again.'),
  ('not a valid image', 'This file is not a photo. Please choose a JPG or PNG picture.'),
  ('heatmap', 'The heatmap is not available.'),
  ('image not found', 'This photo is not available.'),
  ('device token', FriendlyErrors.generic),
];

/// Field name (from a FastAPI 422 list) -> what to tell the user.
String _fieldMessage(String field) {
  switch (field) {
    case 'email':
      return 'Please enter a valid email address.';
    case 'password':
    case 'new_password':
      return FriendlyErrors.weakPassword;
    case 'current_password':
      return 'Please enter your current password.';
    case 'code':
      return 'Please enter the 6-digit code.';
    case 'full_name':
      return 'Please enter a name of 2 to 120 characters.';
    case 'age':
      return 'Please enter an age between 1 and 120.';
    case 'sex':
      return 'Please choose the patient\'s sex.';
    case 'message':
      return 'Please write a little more (at least 5 characters).';
    case 'phone':
      return 'Please enter a valid phone number.';
    case 'surface_type':
      return 'Please choose a body surface.';
    case 'file':
      return 'Please add a photo.';
    case 'comment':
      return 'The comment is too long.';
    default:
      return FriendlyErrors.invalidDetails;
  }
}

String _byStatus(int? code) {
  if (code == null) return FriendlyErrors.generic;
  if (code == 401) return FriendlyErrors.sessionEnded;
  if (code == 403) return 'You are not allowed to do this.';
  if (code == 404) return 'We could not find what you were looking for. It may have been deleted.';
  if (code == 409) return 'This cannot be done right now. Please refresh and try again.';
  if (code == 413) return 'The photo is too large. Please take it again.';
  if (code == 422) return FriendlyErrors.invalidDetails;
  if (code == 423) return 'Too many wrong passwords. Your account is locked for 2 minutes.';
  if (code == 429) return FriendlyErrors.tooManyTries;
  // 502-504: proxy/host says the app is down or asleep (Render, nginx).
  // 520-530: Cloudflare can't reach the backend (e.g. tunnel closed).
  if (code == 502 || code == 503 || code == 504 || (code >= 520 && code <= 530)) {
    return FriendlyErrors.serverDown;
  }
  if (code >= 500) return FriendlyErrors.serverError;
  if (code >= 400) return 'That did not work. Please check the details and try again.';
  return FriendlyErrors.generic;
}

/// Turns server text into a plain sentence, or null if it is not one we know.
String? friendlyFromServerText(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final t = text.toLowerCase();
  for (final (needle, friendly) in _known) {
    if (t.contains(needle)) return friendly;
  }
  // Backend password-strength rules are already plain English.
  if (t.startsWith('password must contain')) return FriendlyErrors.weakPassword;
  return null;
}

/// Turns any Dio error into an [ApiException] with a plain, human message.
ApiException toApiException(Object error) {
  if (error is ApiException) return error;
  if (error is DioException) {
    final res = error.response;
    if (res == null) {
      // Tagged by ServerReachabilityInterceptor after checking the internet.
      final cause = error.error;
      if (cause is ServerUnreachable) return ApiException(FriendlyErrors.serverDown);
      if (cause is NoInternet) return ApiException(FriendlyErrors.noInternet);
      if (isConnectionRefused(cause)) return ApiException(FriendlyErrors.serverDown);
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return ApiException(FriendlyErrors.serverDown);
        case DioExceptionType.connectionError:
          return ApiException(cause is SocketException ? FriendlyErrors.noInternet : FriendlyErrors.serverDown);
        default:
          return ApiException(cause is SocketException ? FriendlyErrors.noInternet : FriendlyErrors.generic);
      }
    }

    final code = res.statusCode;
    dynamic data = res.data;
    // Downloads (heatmap PNG) use responseType=bytes, so an error body is bytes too.
    if (data is List<int>) {
      try {
        data = jsonDecode(utf8.decode(data));
      } catch (_) {}
    }
    String? raw;
    String? friendly;
    int? retry;
    Map<String, dynamic>? details;

    if (data is Map) {
      final detail = data['detail'];
      if (detail is String) {
        raw = detail;
      } else if (detail is List) {
        // FastAPI field validation: say which field is wrong, in words.
        final fields = <String>[];
        final rawParts = <String>[];
        for (final e in detail) {
          if (e is! Map) continue;
          final loc = e['loc'];
          if (loc is List && loc.isNotEmpty) fields.add('${loc.last}');
          rawParts.add('${e['msg']}'.replaceFirst('Value error, ', ''));
        }
        raw = rawParts.join('\n');
        final msgs = <String>{for (final f in fields) _fieldMessage(f)};
        // Password-strength validators: our backend's own sentences.
        final pw = rawParts.any((m) => m.toLowerCase().startsWith('password must contain'));
        if (pw) msgs
          ..remove(FriendlyErrors.invalidDetails)
          ..add(FriendlyErrors.weakPassword);
        friendly = msgs.isEmpty ? FriendlyErrors.invalidDetails : msgs.join('\n');
      } else if (detail is Map) {
        details = Map<String, dynamic>.from(detail);
        raw = (detail['message'] ?? detail['reason'] ?? detail['detail'])?.toString();
        retry = _secondsFrom(detail);
        switch (detail['code']) {
          case 'same_password':
            friendly = 'Your new password must be different from your old password.';
          case 'weak_password':
            friendly = FriendlyErrors.weakPassword;
          case 'invalid_code':
          case 'code_expired':
            friendly = FriendlyErrors.wrongCode;
        }
        // Surface-validator rejection: short, plain text (the capture screens
        // show SurfaceValidationResult.userMessage with the expected surface).
        if (friendly == null && detail.containsKey('expected_surface')) {
          friendly = 'Invalid picture. Please retake.';
        }
      }
      raw ??= data['message']?.toString();
      retry ??= _secondsFrom(data);
    }

    retry ??= int.tryParse(res.headers.value('retry-after') ?? '');
    if (retry == null && raw != null) {
      final m = RegExp(r'(\d+)\s*(?:second|sec)', caseSensitive: false).firstMatch(raw);
      if (m != null) retry = int.tryParse(m.group(1)!);
    }

    friendly ??= friendlyFromServerText(raw) ?? _byStatus(code);
    // Keep the useful number when the server says how long to wait.
    if (code == 429 && retry != null && (raw ?? '').toLowerCase().contains('wait')) {
      friendly = 'Please wait $retry seconds before asking for a new code.';
    }
    if (code == 401 && raw != null && raw.toLowerCase().contains('invalid email or password')) {
      friendly = FriendlyErrors.wrongLogin;
    }

    return ApiException(
      friendly,
      statusCode: code,
      retryAfterSeconds: retry,
      details: details,
      serverText: raw,
    );
  }
  if (error is ServerUnreachable) return ApiException(FriendlyErrors.serverDown);
  if (error is NoInternet) return ApiException(FriendlyErrors.noInternet);
  if (error is SocketException) {
    return ApiException(isConnectionRefused(error) ? FriendlyErrors.serverDown : FriendlyErrors.noInternet);
  }
  if (error is TimeoutException) return ApiException(FriendlyErrors.serverDown);
  return ApiException(FriendlyErrors.generic);
}

int? _secondsFrom(Map<dynamic, dynamic> m) {
  for (final key in const [
    'remaining_seconds',
    'retry_after',
    'retry_after_seconds',
    'seconds_remaining',
    'lockout_seconds',
  ]) {
    final v = m[key];
    if (v is num) return v.toInt();
    if (v is String) {
      final n = int.tryParse(v);
      if (n != null) return n;
    }
  }
  return null;
}
