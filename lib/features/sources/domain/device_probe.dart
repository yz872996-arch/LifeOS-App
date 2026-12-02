import 'dart:io';

import '../../../core/platform/device_info.dart';

/// 本机能力探测结果。
///
/// 每个字段都允许为 null：null 表示“这台机器上无法判断”，
/// 与 false（明确不可用）区分开，评估时按保守策略处理。
class DeviceProbe {
  const DeviceProbe({
    required this.platform,
    required this.manufacturer,
    required this.model,
    required this.osVersion,
    this.sdkInt,
    this.playServices,
    this.healthConnect,
    this.honorHealth,
    this.huaweiHealth,
    this.xiaomiHealth,
    this.bluetooth,
    this.nativeAvailable = false,
    this.error,
  });

  final String platform;
  final String manufacturer;
  final String model;
  final String osVersion;
  final int? sdkInt;
  final bool? playServices;
  final bool? healthConnect;
  final bool? honorHealth;
  final bool? huaweiHealth;
  final bool? xiaomiHealth;
  final bool? bluetooth;

  /// 原生探测通道是否可用。false 时界面会提示“部分项未知”。
  final bool nativeAvailable;
  final String? error;

  String get displayName {
    final brand = manufacturer.trim();
    final name = model.trim();
    if (brand.isEmpty) return name.isEmpty ? platform : name;
    if (name.toLowerCase().startsWith(brand.toLowerCase())) return name;
    return '$brand $name'.trim();
  }

  bool get isAndroid => platform == 'android';
  bool get isIOS => platform == 'ios';
  bool get isWindows => platform == 'windows';

  factory DeviceProbe.fromMap(Map<String, dynamic> map) {
    return DeviceProbe(
      platform: (map['platform'] ?? platformName()).toString(),
      manufacturer: (map['manufacturer'] ?? '').toString(),
      model: (map['model'] ?? '').toString(),
      osVersion: (map['os_version'] ?? '').toString(),
      sdkInt: _asInt(map['sdk_int']),
      playServices: _asBool(map['play_services']),
      healthConnect: _asBool(map['health_connect']),
      honorHealth: _asBool(map['honor_health']),
      huaweiHealth: _asBool(map['huawei_health']),
      xiaomiHealth: _asBool(map['xiaomi_health']),
      bluetooth: _asBool(map['bluetooth']),
      nativeAvailable: map['native'] == true,
      error: map['error']?.toString(),
    );
  }

  /// 原生通道不可用时的兜底：至少能拿到系统与版本。
  factory DeviceProbe.fallback({String? error}) {
    return DeviceProbe(
      platform: platformName(),
      manufacturer: _guessManufacturer(),
      model: '',
      osVersion: Platform.operatingSystemVersion,
      nativeAvailable: false,
      error: error,
    );
  }

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'manufacturer': manufacturer,
    'model': model,
    'os_version': osVersion,
    'sdk_int': sdkInt,
    'play_services': playServices,
    'health_connect': healthConnect,
    'honor_health': honorHealth,
    'huawei_health': huaweiHealth,
    'xiaomi_health': xiaomiHealth,
    'bluetooth': bluetooth,
    'native': nativeAvailable,
    'error': error,
  };
}

String _guessManufacturer() {
  if (Platform.isWindows) return 'Microsoft';
  if (Platform.isMacOS) return 'Apple';
  if (Platform.isIOS) return 'Apple';
  return '';
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value?.toString() ?? '');
}

bool? _asBool(dynamic value) {
  if (value is bool) return value;
  if (value == null) return null;
  final text = value.toString().toLowerCase();
  if (text == 'true' || text == '1') return true;
  if (text == 'false' || text == '0') return false;
  return null;
}
