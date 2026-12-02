import 'package:flutter/services.dart';

import '../api/api_failure.dart';

/// Converts expected infrastructure errors to text that can be shown in UI.
/// Unknown implementation details stay out of user-facing messages.
String userFacingError(Object error, {String fallback = '操作失败，请稍后再试'}) {
  if (error is ApiFailure) return error.message;
  if (error is PlatformException) {
    final message = error.message?.trim();
    return message == null || message.isEmpty ? fallback : message;
  }
  if (error is MissingPluginException) {
    return '当前安装包不支持这个功能';
  }
  return fallback;
}
