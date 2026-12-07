import 'package:dio/dio.dart';

enum ApiFailureKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  rateLimited,
  server,
  badResponse,
  unknown,
}

/// 网络层错误统一映射成可展示的中文文案，界面不直接处理 DioException。
class ApiFailure implements Exception {
  const ApiFailure(
    this.kind,
    this.message, {
    this.statusCode,
    this.authToken,
    this.sessionEpoch,
    this.sessionTokenHash,
  });

  final ApiFailureKind kind;
  final String message;
  final int? statusCode;

  /// 发起这次请求时实际使用的令牌，用于丢弃旧会话迟到的 401。
  final String? authToken;
  final int? sessionEpoch;
  final String? sessionTokenHash;

  bool get isUnauthorized => kind == ApiFailureKind.unauthorized;

  /// 目标地址连不上（断网、域名失效、超时）。
  bool get isUnreachable =>
      kind == ApiFailureKind.network || kind == ApiFailureKind.timeout;

  factory ApiFailure.fromDio(
    DioException error, {
    String? authToken,
    int? sessionEpoch,
    String? sessionTokenHash,
  }) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiFailure(ApiFailureKind.timeout, '连接超时，请检查服务器地址和网络');
      case DioExceptionType.badCertificate:
        return const ApiFailure(ApiFailureKind.network, '服务器证书无效，已停止连接');
      case DioExceptionType.connectionError:
        return const ApiFailure(ApiFailureKind.network, '连不上服务器，请检查地址或网络');
      case DioExceptionType.cancel:
        return const ApiFailure(ApiFailureKind.unknown, '请求已取消');
      case DioExceptionType.badResponse:
        return _fromStatus(
          error.response?.statusCode,
          error.response?.data,
          authToken: authToken,
          sessionEpoch: sessionEpoch,
          sessionTokenHash: sessionTokenHash,
        );
      case DioExceptionType.unknown:
        return const ApiFailure(ApiFailureKind.network, '网络异常，请稍后再试');
    }
  }

  static ApiFailure _fromStatus(
    int? status,
    dynamic data, {
    String? authToken,
    int? sessionEpoch,
    String? sessionTokenHash,
  }) {
    final detail = _detailText(data);
    switch (status) {
      case 401:
        return ApiFailure(
          ApiFailureKind.unauthorized,
          detail ?? '登录已失效，请重新登录',
          statusCode: status,
          authToken: authToken,
          sessionEpoch: sessionEpoch,
          sessionTokenHash: sessionTokenHash,
        );
      case 403:
        return ApiFailure(
          ApiFailureKind.forbidden,
          detail ?? '没有权限执行这个操作',
          statusCode: status,
        );
      case 404:
        return ApiFailure(
          ApiFailureKind.notFound,
          detail ?? '接口不存在，请确认服务器版本',
          statusCode: status,
        );
      case 429:
        return ApiFailure(
          ApiFailureKind.rateLimited,
          detail ?? '操作太频繁，请稍后再试',
          statusCode: status,
        );
      case 422:
        return ApiFailure(
          ApiFailureKind.badResponse,
          '请求参数不正确，请检查输入后重试',
          statusCode: status,
        );
    }
    if (status != null && status >= 500) {
      return ApiFailure(
        ApiFailureKind.server,
        '服务器暂时出错，请稍后再试',
        statusCode: status,
      );
    }
    return ApiFailure(
      ApiFailureKind.badResponse,
      detail ?? '请求失败，请检查输入后重试',
      statusCode: status,
    );
  }

  static String? _detailText(dynamic data) {
    if (data is Map) {
      final detail = data['detail'];
      if (detail is String) return _safeDetail(detail);
      if (detail is List) {
        final parts = detail
            .whereType<Map>()
            .map((item) => item['msg'])
            .whereType<String>()
            .where((msg) => msg.isNotEmpty)
            .toList();
        if (parts.isNotEmpty) return _safeDetail(parts.join('；'));
      }
    }
    return null;
  }

  static String? _safeDetail(String value) {
    final clean = value
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '')
        .trim();
    if (clean.isEmpty) return null;
    return clean.length <= 200 ? clean : '${clean.substring(0, 200)}…';
  }

  @override
  String toString() => 'ApiFailure($kind, $message)';
}
