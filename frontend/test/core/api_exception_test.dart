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

void main() {
  test('detail as string', () {
    final e = toApiException(_err(401, {'detail': 'Invalid credentials'}));
    expect(e.message, 'Invalid credentials');
    expect(e.statusCode, 401);
    expect(e.details, isNull);
  });

  test('detail as object keeps the structured details (422 surface rejection)', () {
    final e = toApiException(_err(422, {
      'detail': {
        'message': 'Wrong body part detected',
        'expected_surface': 'palm',
        'detected_surface': 'nail',
        'confidence': 0.91,
        'threshold': 0.75,
      }
    }));
    expect(e.message, 'Wrong body part detected');
    expect(e.details!['detected_surface'], 'nail');
  });

  test('FastAPI field-validation list is joined, no details map', () {
    final e = toApiException(_err(422, {
      'detail': [
        {'msg': 'Value error, field required'},
        {'msg': 'bad email'},
      ]
    }));
    expect(e.message, 'field required\nbad email');
    expect(e.details, isNull);
  });

  test('Login TC3/TC4: 423 lockout exposes retry seconds', () {
    final e = toApiException(_err(423, {
      'detail': {'message': 'Account locked', 'remaining_seconds': 120}
    }));
    expect(e.statusCode, 423);
    expect(e.retryAfterSeconds, 120);
  });

  test('retry-after header is used as a fallback', () {
    final e = toApiException(_err(429, {'detail': 'Slow down'}, headers: {
      'retry-after': ['42']
    }));
    expect(e.retryAfterSeconds, 42);
  });

  test('no response = connectivity message', () {
    final e = toApiException(DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: DioExceptionType.connectionError,
    ));
    expect(e.statusCode, isNull);
    expect(e.message, contains('Cannot reach the server'));
  });
}
