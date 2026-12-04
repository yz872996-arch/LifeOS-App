import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_client.dart';
import 'package:lifeos_app/core/api/api_failure.dart';
import 'package:lifeos_app/core/platform/windows_renderer_settings.dart';
import 'package:lifeos_app/core/ui/format.dart';

void main() {
  test('服务器地址归一化', () {
    expect(
      ApiClient.normalizeBaseUrl(' 192.168.1.5:8000/ '),
      'http://192.168.1.5:8000',
    );
    expect(
      ApiClient.normalizeBaseUrl('https://a.example.com//'),
      'https://a.example.com',
    );
    expect(
      ApiClient.normalizeBaseUrl('desktop-0fhutt6.tail529b23.ts.net'),
      'https://desktop-0fhutt6.tail529b23.ts.net',
    );
    expect(
      ApiClient.normalizeBaseUrl('127.0.0.1:8000'),
      'http://127.0.0.1:8000',
    );
    expect(ApiClient.normalizeBaseUrl(''), '');
  });

  test('识别明文传输地址', () {
    expect(ApiClient.isPlaintextUrl('192.168.1.5:8000'), isTrue);
    expect(ApiClient.isPlaintextUrl('http://lifeos.local:8000'), isTrue);
    expect(
      ApiClient.isPlaintextUrl('desktop-0fhutt6.tail529b23.ts.net'),
      isFalse,
    );
    expect(ApiClient.isPlaintextUrl('https://10.0.0.2:8443'), isFalse);
  });

  test('数字格式化', () {
    expect(fmtKcal(1420.4), '1,420');
    expect(fmtKcal(null), '—');
    expect(fmtNumber(7.25, fraction: 1), '7.3');
    expect(fmtMoney(1234.5), '1,234.5');
  });

  test('ApiFailure 保留后端 detail', () {
    final request = RequestOptions(path: '/api/v1/auth/pair');
    final failure = ApiFailure.fromDio(
      DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: request,
          statusCode: 400,
          data: {'detail': '配对码无效或已过期，请在管理端重新生成'},
        ),
      ),
    );
    expect(failure.kind, ApiFailureKind.badResponse);
    expect(failure.message, '配对码无效或已过期，请在管理端重新生成');
  });

  test('401 映射为未授权', () {
    final request = RequestOptions(path: '/api/v1/overview');
    final failure = ApiFailure.fromDio(
      DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: request, statusCode: 401),
      ),
    );
    expect(failure.isUnauthorized, isTrue);
    expect(failure.message, '登录已失效，请重新配对');
  });

  test('校验错误和服务器内部错误不直接展示 detail', () {
    final request = RequestOptions(path: '/api/v1/overview');
    final validation = ApiFailure.fromDio(
      DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: request,
          statusCode: 422,
          data: {
            'detail': [
              {
                'loc': ['body', 'secret_field'],
                'msg': 'field required',
              },
            ],
          },
        ),
      ),
    );
    final internal = ApiFailure.fromDio(
      DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: request,
          statusCode: 500,
          data: {'detail': 'Traceback: database password=secret'},
        ),
      ),
    );

    expect(validation.message, '请求参数不正确，请检查输入后重试');
    expect(internal.message, '服务器暂时出错，请稍后再试');
    expect(internal.message, isNot(contains('Traceback')));
  });

  test('Windows 渲染设置可持久化并容错', () {
    final directory = Directory.systemTemp.createTempSync('lifeos-renderer-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final store = WindowsRendererStore(
      filePath: '${directory.path}${Platform.pathSeparator}renderer.ini',
    );

    expect(store.read().gpuAcceleration, isTrue);
    expect(store.read().gpuPreference, WindowsGpuPreference.auto);

    store.write(
      const WindowsRendererSettings(
        gpuAcceleration: false,
        gpuPreference: WindowsGpuPreference.highPerformance,
      ),
    );
    final saved = store.read();
    expect(saved.gpuAcceleration, isFalse);
    expect(saved.gpuPreference, WindowsGpuPreference.highPerformance);

    File(store.filePath!).writeAsStringSync('gpu_acceleration=1\n');
    expect(store.read().gpuAcceleration, isTrue);
    expect(store.read().gpuPreference, WindowsGpuPreference.auto);
  });
}
