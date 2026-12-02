import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/device_probe.dart';

/// 原生能力探测。Android 走 Kotlin 实现，iOS 走 Swift 实现，
/// Windows 没有原生实现时返回系统信息并标记 native=false。
class ProbeService {
  const ProbeService();

  static const _channel = MethodChannel('lifeos/device_probe');

  Future<DeviceProbe> probe() async {
    try {
      final result = await _channel
          .invokeMapMethod<String, dynamic>('probe')
          .timeout(const Duration(seconds: 4));
      if (result == null) {
        return DeviceProbe.fallback(error: '探测没有返回结果');
      }
      return DeviceProbe.fromMap(result);
    } on TimeoutException {
      return DeviceProbe.fallback(error: '本机检测超时，可以稍后重试');
    } on MissingPluginException {
      return DeviceProbe.fallback(error: '当前平台没有原生探测实现');
    } on PlatformException catch (error) {
      return DeviceProbe.fallback(error: error.message ?? '原生探测失败');
    }
  }
}
