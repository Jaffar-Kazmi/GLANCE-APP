import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Marks a request that failed because OUR server could not be reached while
/// the phone's internet itself is working (backend stopped, sleeping, tunnel
/// closed, wrong address). [toApiException] turns it into
/// [FriendlyErrors.serverDown] instead of "No internet connection".
class ServerUnreachable implements Exception {
  const ServerUnreachable(this.cause);
  final Object? cause;

  @override
  String toString() => 'ServerUnreachable($cause)';
}

/// Marks a request that failed because the phone has no internet at all.
class NoInternet implements Exception {
  const NoInternet(this.cause);
  final Object? cause;

  @override
  String toString() => 'NoInternet($cause)';
}

/// When a request gets no answer at all, checks whether the internet works
/// (a quick DNS lookup of well-known hosts). If it does, the problem is our
/// server, not the user's connection, so the error is tagged
/// [ServerUnreachable]; if it does not, it is tagged [NoInternet].
class ServerReachabilityInterceptor extends Interceptor {
  ServerReachabilityInterceptor({Future<bool> Function()? internetCheck})
      : _internetCheck = internetCheck ?? hasInternet;

  final Future<bool> Function() _internetCheck;

  static const _probeHosts = ['google.com', 'cloudflare.com'];

  /// True when at least one well-known host resolves within 3 seconds.
  static Future<bool> hasInternet() async {
    if (kIsWeb) return true; // A browser that loaded the app is online.
    for (final host in _probeHosts) {
      try {
        final r = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
        if (r.isNotEmpty && r.first.rawAddress.isNotEmpty) return true;
      } catch (_) {}
    }
    return false;
  }

  static bool _noAnswer(DioException e) {
    if (e.response != null) return false;
    if (e.error is ServerUnreachable || e.error is NoInternet) return false;
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.unknown:
        return true;
      default:
        return false;
    }
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    if (!_noAnswer(err)) {
      handler.next(err);
      return;
    }
    // A refused connection means a machine answered but nothing is serving
    // the API there: always our server, never the user's internet.
    final online = isConnectionRefused(err.error) || await _internetCheck();
    handler.next(err.copyWith(
      error: online ? ServerUnreachable(err.error) : NoInternet(err.error),
    ));
  }
}

/// "Connection refused" / "connection reset" from any platform.
bool isConnectionRefused(Object? error) {
  if (error is! SocketException) return false;
  const codes = {111, 61, 10061, 104, 54, 10054}; // Linux/Android, macOS/iOS, Windows
  final code = error.osError?.errorCode;
  if (code != null && codes.contains(code)) return true;
  final text = '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
  return text.contains('connection refused') || text.contains('connection reset');
}
