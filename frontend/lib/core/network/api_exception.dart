import 'dart:convert';

import 'package:dio/dio.dart';

/// One clean error type for the whole UI: just show [message].
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.retryAfterSeconds, this.details});

  final String message;
  final int? statusCode;

  /// The server's structured `detail` object, when it sent one (e.g. the
  /// HTTP 422 surface-validation rejection carries `expected_surface`,
  /// `detected_surface`, `confidence` and `threshold`). Null otherwise.
  final Map<String, dynamic>? details;

  /// Filled for HTTP 423 (account locked) when the server tells us how long.
  final int? retryAfterSeconds;

  @override
  String toString() => message;
}

/// Turns any Dio error into an [ApiException] with a readable message.
ApiException toApiException(Object error) {
  if (error is ApiException) return error;
  if (error is DioException) {
    final res = error.response;
    if (res == null) {
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return ApiException('The server took too long to respond. Please try again.');
        default:
          return ApiException(
            'Cannot reach the server. Check your internet and the server address (AppConfig.baseUrl).',
          );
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
    String? message;
    int? retry;
    Map<String, dynamic>? details;

    if (data is Map) {
      final detail = data['detail'];
      if (detail is String) {
        message = detail;
      } else if (detail is List) {
        message = detail
            .map((e) => e is Map ? _clean('${e['msg']}') : '$e')
            .join('\n');
      } else if (detail is Map) {
        details = Map<String, dynamic>.from(detail);
        message = (detail['message'] ?? detail['reason'] ?? detail['detail'])?.toString();
        retry = _secondsFrom(detail);
      }
      message ??= data['message']?.toString();
      retry ??= _secondsFrom(data);
    }

    retry ??= int.tryParse(res.headers.value('retry-after') ?? '');
    if (retry == null && message != null) {
      final m = RegExp(r'(\d+)\s*(?:second|sec)', caseSensitive: false).firstMatch(message);
      if (m != null) retry = int.tryParse(m.group(1)!);
    }

    return ApiException(
      message ?? 'Something went wrong (HTTP $code). Please try again.',
      statusCode: code,
      retryAfterSeconds: retry,
      details: details,
    );
  }
  return ApiException('Something went wrong. Please try again.');
}

String _clean(String msg) => msg.replaceFirst('Value error, ', '');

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
