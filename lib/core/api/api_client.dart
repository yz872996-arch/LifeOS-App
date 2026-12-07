import 'package:dio/dio.dart';

import '../auth/token_store.dart';
import 'api_failure.dart';

class ApiClient {
  ApiClient({
    required String baseUrl,
    this.tokenStore,
    this.idlePoolReset = const Duration(minutes: 2),
  }) : _baseUrl = normalizeBaseUrl(baseUrl) {
    _dio = _buildDio();
  }

  final String _baseUrl;
  final TokenStore? tokenStore;
  final Duration idlePoolReset;

  late Dio _dio;
  DateTime _lastUsedAt = DateTime.now();

  String? _tokenFrom(DioException error) {
    final raw = error.requestOptions.headers['Authorization']?.toString();
    if (raw == null || !raw.startsWith('Bearer ')) return null;
    final token = raw.substring('Bearer '.length).trim();
    return token.isEmpty ? null : token;
  }

  int? _epochFrom(DioException error) {
    final value = error.requestOptions.extra['session_epoch'];
    return value is int ? value : null;
  }

  String? _tokenHashFrom(DioException error) {
    final value = error.requestOptions.extra['session_token_hash'];
    return value is String && value.isNotEmpty ? value : null;
  }

  ApiFailure _failureFrom(DioException error) {
    return ApiFailure.fromDio(
      error,
      authToken: _tokenFrom(error),
      sessionEpoch: _epochFrom(error),
      sessionTokenHash: _tokenHashFrom(error),
    );
  }

  /// 空闲超过这个时长就先丢掉连接池。公共隧道/反向代理通常在 1 分钟左右
  /// 回收空闲 keep-alive 连接，而客户端并不知道，下一次请求会复用一条
  /// 已经死掉的 socket，表现就是“放着不动一会儿，再点就转圈到超时”。
  Dio _buildDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        headers: const {'Accept': 'application/json'},
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final needsAuth = options.extra['auth'] != false;
          final token = tokenStore?.cachedToken;
          if (needsAuth && token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
            final lease = tokenStore!.sessionLease;
            options.extra['session_epoch'] = lease.epoch;
            options.extra['session_token_hash'] = lease.tokenHash;
          }
          handler.next(options);
        },
      ),
    );
    return dio;
  }

  /// 换一套全新的连接池：旧的强制关闭，避免把死连接带到重试里。
  Dio _resetPool() {
    final previous = _dio;
    _dio = _buildDio();
    try {
      previous.close(force: true);
    } catch (_) {
      // 关闭失败不影响新连接池
    }
    return _dio;
  }

  void _ensureLivePool() {
    final idle = DateTime.now().difference(_lastUsedAt);
    if (idle > idlePoolReset) _resetPool();
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    bool retryOnUnreachable = true,
  }) async {
    _ensureLivePool();
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _dio.get<dynamic>(
          path,
          queryParameters: query,
          options: Options(
            extra: {'auth': authenticated},
            connectTimeout: connectTimeout,
            receiveTimeout: receiveTimeout,
          ),
        );
        _lastUsedAt = DateTime.now();
        return _asMap(response.data);
      } on DioException catch (error) {
        final failure = _failureFrom(error);
        // 手机刚唤醒、Funnel 换路由时第一次连接常被卡掉；
        // GET 是幂等的，退避后补一次能救回大部分“打开就超时”。
        final canRetry =
            retryOnUnreachable &&
            attempt == 0 &&
            (failure.kind == ApiFailureKind.network ||
                failure.kind == ApiFailureKind.timeout);
        if (!canRetry) throw failure;
        // 超时多半是复用了死连接，重试前直接换一套连接池。
        _resetPool();
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
    throw const ApiFailure(ApiFailureKind.network, '连不上服务器，请检查地址或网络');
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? data,
    bool authenticated = true,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
    _ensureLivePool();
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        options: Options(
          extra: {'auth': authenticated},
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );
      _lastUsedAt = DateTime.now();
      return _asMap(response.data);
    } on DioException catch (error) {
      throw _failureFrom(error);
    }
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Object? data,
    bool authenticated = true,
  }) async {
    _ensureLivePool();
    try {
      final response = await _dio.put<dynamic>(
        path,
        data: data,
        options: Options(extra: {'auth': authenticated}),
      );
      _lastUsedAt = DateTime.now();
      return _asMap(response.data);
    } on DioException catch (error) {
      throw _failureFrom(error);
    }
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Object? data,
    bool authenticated = true,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
    _ensureLivePool();
    try {
      final response = await _dio.patch<dynamic>(
        path,
        data: data,
        options: Options(
          extra: {'auth': authenticated},
          sendTimeout: sendTimeout,
          receiveTimeout: receiveTimeout,
        ),
      );
      _lastUsedAt = DateTime.now();
      return _asMap(response.data);
    } on DioException catch (error) {
      throw _failureFrom(error);
    }
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const ApiFailure(ApiFailureKind.badResponse, '服务器返回了无法解析的数据');
  }

  void close() => _dio.close(force: true);

  /// 地址是否会在网络上以明文传输凭据与业务数据。
  static bool isPlaintextUrl(String raw) {
    return normalizeBaseUrl(raw).startsWith('http://');
  }

  /// 去掉结尾斜杠；局域网地址补 http，公网域名补 https。
  static String normalizeBaseUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return value;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      final host = value.split('/').first;
      final portMatch = RegExp(r':(\d+)$').firstMatch(host);
      final port = portMatch?.group(1);
      final local =
          host.startsWith('localhost') ||
          host.startsWith('127.') ||
          host.startsWith('10.') ||
          host.startsWith('192.168.') ||
          RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(host) ||
          host.startsWith('[::1]');
      final https = port == '443' || (!local && port == null);
      value = '${https ? 'https' : 'http'}://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
}
