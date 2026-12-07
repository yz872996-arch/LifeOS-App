import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'device_info.dart';

class PhoneHealthStatus {
  const PhoneHealthStatus({
    required this.platform,
    required this.supported,
    required this.enabled,
    required this.running,
    required this.permissionGranted,
    required this.notificationGranted,
    required this.sensorAvailable,
    required this.daysRecorded,
    this.sensorKind,
    this.lastDay,
    this.error,
  });

  final String platform;
  final bool supported;
  final bool enabled;
  final bool running;
  final bool permissionGranted;
  final bool notificationGranted;
  final bool sensorAvailable;
  final int daysRecorded;
  final String? sensorKind;
  final String? lastDay;
  final String? error;

  bool get canCollect => supported && sensorAvailable;

  factory PhoneHealthStatus.unsupported([String? error]) {
    return PhoneHealthStatus(
      platform: platformName(),
      supported: false,
      enabled: false,
      running: false,
      permissionGranted: false,
      notificationGranted: false,
      sensorAvailable: false,
      daysRecorded: 0,
      error: error,
    );
  }

  factory PhoneHealthStatus.fromMap(Map<String, dynamic> map) {
    return PhoneHealthStatus(
      platform: (map['platform'] ?? '').toString(),
      supported: map['supported'] == true,
      enabled: map['enabled'] == true,
      running: map['running'] == true,
      permissionGranted: map['permission_granted'] == true,
      notificationGranted: map['notification_granted'] == true,
      sensorAvailable: map['sensor_available'] == true,
      daysRecorded: _asInt(map['days_recorded']),
      sensorKind: map['sensor_kind']?.toString(),
      lastDay: map['last_day']?.toString(),
      error: map['error']?.toString(),
    );
  }
}

class PhoneDaySummary {
  const PhoneDaySummary({
    required this.date,
    required this.steps,
    required this.distanceKm,
    required this.activeKcal,
    required this.exerciseMin,
    this.sleepHours,
    this.avgHr,
    this.restingHr,
    this.latestHr,
    this.latestHrAt,
    this.latestHrSource,
    this.source = 'phone_sensor',
  });

  final String date;
  final int steps;
  final double distanceKm;
  final double activeKcal;
  final int exerciseMin;
  final double? sleepHours;

  /// 当天平均心率（HealthKit 的 heartRate 按天求平均）。
  final double? avgHr;

  /// 当天静息心率。
  final double? restingHr;

  /// 最近一条心率样本，不是当天平均值。
  final double? latestHr;
  final DateTime? latestHrAt;
  final String? latestHrSource;
  final String source;

  factory PhoneDaySummary.fromMap(Map<String, dynamic> map) {
    return PhoneDaySummary(
      date: (map['date'] ?? '').toString(),
      steps: _asInt(map['steps']),
      distanceKm: _asDouble(map['distance_km']),
      activeKcal: _asDouble(map['active_kcal']),
      exerciseMin: _asInt(map['exercise_min']),
      sleepHours: map['sleep_hours'] == null
          ? null
          : _asDouble(map['sleep_hours']),
      avgHr: map['avg_hr'] == null ? null : _asDouble(map['avg_hr']),
      restingHr: map['resting_hr'] == null
          ? null
          : _asDouble(map['resting_hr']),
      latestHr: map['latest_hr'] == null ? null : _asDouble(map['latest_hr']),
      latestHrAt: _asDateTime(map['latest_hr_at']),
      latestHrSource: map['latest_hr_source']?.toString(),
      source: (map['source'] ?? 'phone_sensor').toString(),
    );
  }

  Map<String, dynamic> toApiJson() {
    return {
      'date': date,
      'steps': steps,
      'distance_km': distanceKm,
      'active_kcal': activeKcal,
      'exercise_min': exerciseMin,
      if (sleepHours != null) 'sleep_hours': sleepHours,
      if (avgHr != null) 'avg_hr': avgHr,
      if (restingHr != null) 'resting_hr': restingHr,
      if (latestHr != null) 'latest_hr': latestHr,
      if (latestHrAt != null)
        'latest_hr_at': latestHrAt!.toUtc().toIso8601String(),
      if (latestHrSource != null && latestHrSource!.trim().isNotEmpty)
        'latest_hr_source': latestHrSource!.trim(),
      'source': source,
    };
  }
}

/// Android 系统计步服务与 iOS HealthKit 的统一桥接。
class PhoneHealthBridge {
  const PhoneHealthBridge();

  static const _channel = MethodChannel('lifeos/phone_health');

  bool get supportedPlatform => Platform.isAndroid || Platform.isIOS;

  Future<PhoneHealthStatus> status() async {
    if (!supportedPlatform) return PhoneHealthStatus.unsupported();
    try {
      final result = await _channel
          .invokeMapMethod<String, dynamic>('status')
          .timeout(const Duration(seconds: 6));
      if (result == null) {
        return PhoneHealthStatus.unsupported('手机采集没有返回状态');
      }
      return PhoneHealthStatus.fromMap(result);
    } on TimeoutException {
      return PhoneHealthStatus.unsupported('读取手机采集状态超时');
    } on MissingPluginException {
      return PhoneHealthStatus.unsupported('当前安装包没有手机采集模块');
    } on PlatformException catch (error) {
      return PhoneHealthStatus.unsupported(error.message ?? '手机采集不可用');
    }
  }

  Future<PhoneHealthStatus> enable() async {
    final result = await _channel
        .invokeMapMethod<String, dynamic>('enable')
        .timeout(const Duration(seconds: 30));
    if (result == null) {
      throw const PhoneHealthException('系统没有返回采集状态');
    }
    return PhoneHealthStatus.fromMap(result);
  }

  Future<PhoneHealthStatus> disable() async {
    final result = await _channel
        .invokeMapMethod<String, dynamic>('disable')
        .timeout(const Duration(seconds: 10));
    if (result == null) {
      throw const PhoneHealthException('系统没有返回采集状态');
    }
    return PhoneHealthStatus.fromMap(result);
  }

  Future<List<PhoneDaySummary>> read({int days = 31, String? cursor}) async {
    final result = await _channel
        .invokeListMethod<dynamic>('read', {
          'days': days.clamp(1, 31),
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        })
        .timeout(const Duration(seconds: 45));
    return (result ?? const [])
        .whereType<Map>()
        .map((item) => PhoneDaySummary.fromMap(Map<String, dynamic>.from(item)))
        .where((item) => item.date.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> openSettings() async {
    await _channel.invokeMethod<void>('openSettings');
  }
}

class PhoneHealthException implements Exception {
  const PhoneHealthException(this.message);

  final String message;

  @override
  String toString() => message;
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime? _asDateTime(dynamic value) {
  final parsed = DateTime.tryParse((value ?? '').toString().trim());
  return parsed?.toLocal();
}
