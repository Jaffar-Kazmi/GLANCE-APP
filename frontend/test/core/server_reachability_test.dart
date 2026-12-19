// "Server down" must never be shown as "No internet connection", and vice versa.
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/server_reachability_interceptor.dart';

/// Adapter whose every request fails before any answer, like a dead server.
class _FailingAdapter implements HttpClientAdapter {
  _FailingAdapter(this.error);
  final Object error;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    throw DioException(requestOptions: o, type: DioExceptionType.connectionError, error: error);
  }

  @override
  void close({bool force = false}) {}
}

Future<String> _messageFor(Object socketError, {required bool internet}) async {
  final dio = Dio(BaseOptions(baseUrl: 'http://test/v1'))
    ..httpClientAdapter = _FailingAdapter(socketError)
    ..interceptors.add(ServerReachabilityInterceptor(internetCheck: () async => internet));
  try {
    await dio.get<dynamic>('/health');
    fail('should have thrown');
  } on DioException catch (e) {
    return toApiException(e).message;
  }
}

void main() {
  const lookupFailed = SocketException('Failed host lookup: api.example.com');
  const refused = SocketException('Connection refused', osError: OSError('Connection refused', 111));

  test('internet works but backend does not answer -> server down', () async {
    expect(await _messageFor(lookupFailed, internet: true), FriendlyErrors.serverDown);
  });

  test('no internet at all -> no internet', () async {
    expect(await _messageFor(lookupFailed, internet: false), FriendlyErrors.noInternet);
  });

  test('connection refused is always the server', () async {
    expect(await _messageFor(refused, internet: false), FriendlyErrors.serverDown);
    expect(toApiException(refused).message, FriendlyErrors.serverDown);
    expect(FriendlyErrors.of(refused), FriendlyErrors.serverDown);
  });

  test('host says the app is down (Render 502/503, Cloudflare 530)', () {
    for (final s in [502, 503, 504, 521, 522, 530]) {
      final ro = RequestOptions(path: '/x');
      final e = DioException(
        requestOptions: ro,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: ro, statusCode: s, data: '<html>down</html>'),
      );
      expect(toApiException(e).message, FriendlyErrors.serverDown, reason: '$s');
    }
  });

  test('server-down text asks to come back later, without tech words', () {
    expect(FriendlyErrors.serverDown, contains('try again later'));
    expect(FriendlyErrors.serverDown.toLowerCase(), isNot(contains('internet')));
  });
}
