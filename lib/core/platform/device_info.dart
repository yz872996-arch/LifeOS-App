import 'dart:io';

/// 平台名写进后端设备记录，方便管理端区分设备。
String platformName() {
  if (Platform.isIOS) return 'ios';
  if (Platform.isAndroid) return 'android';
  if (Platform.isWindows) return 'windows';
  if (Platform.isMacOS) return 'macos';
  if (Platform.isLinux) return 'linux';
  return 'unknown';
}

String defaultDeviceLabel() {
  if (Platform.isIOS) return '我的 iPhone';
  if (Platform.isAndroid) return '我的 Android';
  if (Platform.isWindows) return '我的 Windows';
  if (Platform.isMacOS) return '我的 Mac';
  return '我的设备';
}
