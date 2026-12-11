import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One recorded request + the canned answer for it.
class FakeCall {
  FakeCall(this.options, this.body);
  final RequestOptions options;
  final dynamic body; // String for JSON, FormData fields for multipart
}

typedef Responder = ({int status, Object? body}) Function(RequestOptions o);

/// Dio adapter that never touches the network (no extra packages needed).
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.respond);
  final Responder respond;
  final List<FakeCall> calls = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(FakeCall(options, options.data));
    final r = respond(options);
    final body = r.body;
    if (body is List<int>) {
      return ResponseBody.fromBytes(body, r.status, headers: {
        Headers.contentTypeHeader: ['image/png'],
      });
    }
    return ResponseBody.fromString(jsonEncode(body ?? {}), r.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Dio fakeDio(Responder respond, {List<FakeAdapter>? capture}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test/v1'));
  final a = FakeAdapter(respond);
  dio.httpClientAdapter = a;
  capture?.add(a);
  return dio;
}

/// Field value of a multipart request.
String? formField(FakeCall c, String name) {
  final d = c.body;
  if (d is! FormData) return null;
  for (final f in d.fields) {
    if (f.key == name) return f.value;
  }
  return null;
}
