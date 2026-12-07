import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 可注入的当前时刻，用于让 golden 和定时文案测试不依赖真实运行时间。
final greetingNowProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 概览页的时间问候语。夜里不硬说“早上好”，按 24 小时分段。
String smartGreeting(DateTime now) {
  final hour = now.hour;
  if (hour >= 5 && hour < 11) return '早上好';
  if (hour >= 11 && hour < 14) return '中午好';
  if (hour >= 14 && hour < 23) return '晚上好';
  if (hour >= 23 || hour < 1) return '夜深了';
  return '凌晨时分';
}
