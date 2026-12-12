import 'package:dio/dio.dart';
import 'package:glance_app/core/services/auth_session.dart';
import 'package:glance_app/core/storage/secure_storage_service.dart';

enum RefreshResult { ok, rejected, offline }

/// Step 3 of the integration guide:
///  * adds `Authorization: Bearer <access_token>` to every private request
///  * on HTTP 401 it silently refreshes the token ONCE and retries
///  * if the refresh is refused, clears storage and sends the user to Login
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._dio);
  final Dio _dio;

  static const List<String> _publicPaths = [
    '/auth/login',
    '/auth/signup',
    '/auth/verify-email',
    '/auth/resend-code',
    // Password reset + Google sign-in run while logged OUT. They must never
    // carry a stale Bearer token, and a 401 from them (e.g. wrong code) must
    // not trigger a token refresh / forced logout.
    '/auth/forgot-password',
    '/auth/reset-password',
    '/auth/google',
    '/auth/google/verify',
    '/auth/google/resend',
    '/auth/refresh',
    '/health',
  ];

  Future<RefreshResult>? _refreshing;

  bool _isPublic(RequestOptions o) => _publicPaths.any(o.path.endsWith);

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (!_isPublic(options)) {
      final token = await SecureStorageService.I.accessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final unauthorized = err.response?.statusCode == 401;
    if (!unauthorized || _isPublic(req) || req.extra['retried'] == true) {
      handler.next(err);
      return;
    }

    final result = await _refresh();
    if (result == RefreshResult.rejected) {
      await AuthSession.I.endSession(
        revoke: false,
        message: 'Session expired, please log in again.',
      );
      handler.next(err);
      return;
    }
    if (result == RefreshResult.offline) {
      handler.next(err);
      return;
    }

    try {
      final token = await SecureStorageService.I.accessToken();
      req.headers['Authorization'] = 'Bearer $token';
      req.extra['retried'] = true;
      final body = req.data;
      if (body is FormData) req.data = body.clone();
      final response = await _dio.fetch<dynamic>(req);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    } catch (_) {
      handler.next(err);
    }
  }

  /// Public: used by the "Session expiring, continue?" prompt (FR-1.8).
  Future<bool> refresh() async => (await _refresh()) == RefreshResult.ok;

  // One refresh at a time, even if several requests fail together.
  Future<RefreshResult> _refresh() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<RefreshResult> _doRefresh() async {
    final storage = SecureStorageService.I;
    final refreshToken = await storage.refreshToken();
    if (refreshToken == null) return RefreshResult.rejected;
    try {
      final res = await _dio.post<dynamic>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = res.data;
      if (data is! Map || data['access_token'] == null) return RefreshResult.rejected;
      await storage.saveTokens(
        access: data['access_token'] as String,
        refresh: data['refresh_token'] as String?,
      );
      return RefreshResult.ok;
    } on DioException catch (e) {
      return e.response == null ? RefreshResult.offline : RefreshResult.rejected;
    } catch (_) {
      return RefreshResult.rejected;
    }
  }
}
