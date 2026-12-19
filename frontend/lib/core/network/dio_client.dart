import 'package:dio/dio.dart';
import 'package:glance_app/core/config/app_config.dart';
import 'package:glance_app/core/network/auth_interceptor.dart';
import 'package:glance_app/core/network/server_reachability_interceptor.dart';

/// The single Dio instance used for every API call.
class DioClient {
  DioClient._() {
    dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
        headers: const {'Accept': 'application/json'},
      ),
    );
    _interceptor = AuthInterceptor(dio);
    dio.interceptors.add(_interceptor);
    // Tells "server down" apart from "no internet" when a call gets no answer.
    dio.interceptors.add(ServerReachabilityInterceptor());
  }

  static final DioClient I = DioClient._();

  late final Dio dio;
  late final AuthInterceptor _interceptor;

  /// Gets a fresh access token using the saved refresh token.
  Future<bool> refreshSession() => _interceptor.refresh();
}
