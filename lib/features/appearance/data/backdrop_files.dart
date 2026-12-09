import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 自定义背景只允许删除 App 支持目录下、由本功能生成的文件。
///
/// 路径来自 SharedPreferences，不能把任意字符串直接交给 `File.delete()`。
bool isBackdropFileName(String name) {
  final lower = name.toLowerCase();
  return lower.startsWith('backdrop_') && lower.length > 'backdrop_'.length;
}

bool isSafeBackdropPath({required String root, required String path}) {
  if (path.trim().isEmpty) return false;
  final normalizedRoot = p.normalize(p.absolute(root));
  final normalizedPath = p.normalize(p.absolute(path));
  if (normalizedPath == normalizedRoot) return false;
  if (!p.isWithin(normalizedRoot, normalizedPath)) return false;
  return isBackdropFileName(p.basename(normalizedPath));
}

Future<void> deleteBackdropFile(String? path) async {
  if (path == null || path.trim().isEmpty) return;
  final directory = await getApplicationSupportDirectory();
  if (!isSafeBackdropPath(root: directory.path, path: path)) return;
  final file = File(path);
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {
    // 旧文件被占用时留给系统清理。
  }
}
