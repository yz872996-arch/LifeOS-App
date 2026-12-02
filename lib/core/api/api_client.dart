import 'package:dio/dio.dart';

import '../auth/token_store.dart';
import 'api_failure.dart';

class ApiClient {
  ApiClient({required String baseUrl, this.tokenStore})
    : _dio = Dio(
        BaseOptions(
          baseUrl: normalizeBaseUrl(baseUrl),
          connectTimeout: const Duration(seconds: 8),
          sendTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          headers: const {'Accept': 'application/json'},
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final needsAuth = options.extra['auth'] != false;
          final token = tokenStore?.cachedToken;
          if (needsAuth && token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final TokenStore? tokenStore;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
    bool authenticated = true,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: query,
        options: Options(extra: {'auth': authenticated}),
      );
      return _asMap(response.data);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? data,
    bool authenticated = true,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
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
      return _asMap(response.data);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Object? data,
    bool authenticated = true,
  }) async {
    try {
      final response = await _dio.put<dynamic>(
        path,
        data: data,
        options: Options(extra: {'auth': authenticated}),
      );
      return _asMap(response.data);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Object? data,
    bool authenticated = true,
    Duration? sendTimeout,
    Duration? receiveTimeout,
  }) async {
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
      return _asMap(response.data);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const ApiFailure(ApiFailureKind.badResponse, '服务器返回了无法解析的数据');
  }

  void close() => _dio.close(force: true);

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
