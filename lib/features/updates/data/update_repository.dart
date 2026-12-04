import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/config/app_config.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/client_release.dart';
import '../domain/release_download.dart';
import '../domain/release_signature.dart';

final updateRepositoryProvider = Provider<UpdateRepository>(
  (ref) => UpdateRepository(ref),
);

class UpdateRepository {
  UpdateRepository(this._ref);

  static const _nativeChannel = MethodChannel('lifeos/app_update');

  final Ref _ref;

  Future<ClientRelease?> check() async {
    final platform = _platformName;
    if (platform == null) return null;
    try {
      final json = await _ref
          .read(apiClientProvider)
          .getJson('/api/v1/releases/latest', query: {'platform': platform});
      final release = ClientRelease.fromJson(json);
      final signed = await verifyReleaseSignature(
        release,
        publicKeyBase64: AppConfig.updatePublicKey,
      );
      if (!signed) {
        throw const ApiFailure(ApiFailureKind.badResponse, '更新清单签名无效，已停止更新');
      }
      return release;
    } on ApiFailure catch (failure) {
      if (failure.statusCode == 404) return null;
      rethrow;
    } on FormatException {
      throw const ApiFailure(ApiFailureKind.badResponse, '服务器返回的更新清单格式不正确');
    }
  }

  Future<PreparedUpdate> downloadAndPrepare(
    ClientRelease release, {
    void Function(int received, int total)? onProgress,
  }) async {
    final platform = _platformName;
    if (platform == null) {
      throw const ApiFailure(ApiFailureKind.badResponse, '当前平台不支持在线更新');
    }
    final baseUrl = ApiClient.normalizeBaseUrl(_ref.read(serverUrlProvider));
    final url = resolveReleaseDownloadUrl(baseUrl, release.downloadUrl);
    final packageName = p.basename(release.file.replaceAll(r'\', '/'));
    if (packageName.isEmpty || packageName == '.' || packageName == '..') {
      throw const ApiFailure(ApiFailureKind.badResponse, '升级包文件名无效');
    }
    final temp = await getTemporaryDirectory();
    final directory = Directory(
      p.join(temp.path, 'lifeos_updates', release.version),
    );
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
    await directory.create(recursive: true);
    final package = File(p.join(directory.path, packageName));
    final token = _ref.read(tokenStoreProvider).cachedToken;
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    try {
      await dio.download(
        url,
        package.path,
        onReceiveProgress: onProgress,
        options: Options(
          headers: {
            if (token != null &&
                token.isNotEmpty &&
                shouldAuthenticateReleaseDownload(baseUrl, url))
              'Authorization': 'Bearer $token',
          },
        ),
      );
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    } finally {
      dio.close(force: true);
    }

    if (release.size > 0 && await package.length() != release.size) {
      throw const ApiFailure(ApiFailureKind.badResponse, '升级包大小与清单不一致');
    }
    final digest = await sha256.bind(package.openRead()).first;
    if (digest.toString().toLowerCase() != release.sha256) {
      await package.delete();
      throw const ApiFailure(ApiFailureKind.badResponse, '升级包校验失败，文件可能下载不完整');
    }

    if (Platform.isWindows) {
      final source = await _extractWindows(package, directory);
      final executable = p.basename(Platform.resolvedExecutable);
      if (!File(p.join(source.path, executable)).existsSync()) {
        throw const ApiFailure(
          ApiFailureKind.badResponse,
          '升级包中没有找到 LifeOS 主程序',
        );
      }
      final script = await _writeWindowsUpdater(source, directory);
      return PreparedUpdate(
        packagePath: package.path,
        updaterPath: script.path,
      );
    }
    if (Platform.isAndroid) {
      return PreparedUpdate(packagePath: package.path);
    }
    throw const ApiFailure(ApiFailureKind.badResponse, '当前平台不支持自动安装');
  }

  Future<String?> install(PreparedUpdate prepared) async {
    if (!Platform.isAndroid) return null;
    final result = await _nativeChannel.invokeMapMethod<String, dynamic>(
      'installApk',
      {'path': prepared.packagePath},
    );
    return result?['message']?.toString();
  }

  Future<void> launchWindowsUpdater(PreparedUpdate prepared) async {
    if (!Platform.isWindows || prepared.updaterPath == null) {
      throw const ApiFailure(ApiFailureKind.badResponse, '更新脚本没有准备好');
    }
    await Process.start(
      'powershell.exe',
      [
        '-NoProfile',
        // RemoteSigned 允许我们刚写到临时目录的本地脚本，同时不会放行
        // 带 Internet 标记的未签名脚本；它比 Bypass 收敛，也不依赖用户机器
        // 的 LocalMachine 策略（默认可能是 Restricted，会把更新挡掉）。
        '-ExecutionPolicy',
        'RemoteSigned',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-File',
        prepared.updaterPath!,
        '-AppPid',
        '$pid',
      ],
      mode: ProcessStartMode.detached,
      // Windows 上 detached 直启 powershell 会在父进程退出时丢失子进程，
      // 经系统 shell 转一层后更新脚本才能在主程序退出后继续执行。
      runInShell: true,
    );
  }

  String? get _platformName {
    if (Platform.isWindows) return 'windows';
    if (Platform.isAndroid) return 'android';
    return null;
  }

  Future<Directory> _extractWindows(File package, Directory directory) async {
    final target = Directory(p.join(directory.path, 'extracted'));
    await target.create(recursive: true);
    final archive = ZipDecoder().decodeBytes(await package.readAsBytes());
    for (final entry in archive) {
      if (!entry.isFile) continue;
      final normalized = p.normalize(p.join(target.path, entry.name));
      if (!p.isWithin(target.path, normalized)) {
        throw const ApiFailure(ApiFailureKind.badResponse, '升级包包含不安全的文件路径');
      }
      final output = File(normalized);
      await output.parent.create(recursive: true);
      await output.writeAsBytes(entry.content as List<int>, flush: true);
    }
    final executable = p.basename(Platform.resolvedExecutable);
    if (File(p.join(target.path, executable)).existsSync()) return target;
    for (final child in await target.list(followLinks: false).toList()) {
      if (child is Directory &&
          File(p.join(child.path, executable)).existsSync()) {
        return child;
      }
    }
    return target;
  }

  Future<File> _writeWindowsUpdater(
    Directory source,
    Directory workDirectory,
  ) async {
    final installDirectory = Directory(p.dirname(Platform.resolvedExecutable));
    final executable = Platform.resolvedExecutable;
    final script = File(p.join(workDirectory.path, 'apply_update.ps1'));
    final log = p.join(workDirectory.path, 'update.log');
    final content = buildWindowsUpdaterScript(
      sourcePath: source.path,
      installPath: installDirectory.path,
      executablePath: executable,
      logPath: log,
    );
    await script.writeAsString(content, flush: true);
    return script;
  }
}

String buildWindowsUpdaterScript({
  required String sourcePath,
  required String installPath,
  required String executablePath,
  required String logPath,
}) {
  return '''
param([int]\$AppPid)
\$ErrorActionPreference = 'Stop'
\$log = '${_psQuote(logPath)}'
try {
  Wait-Process -Id \$AppPid -Timeout 60 -ErrorAction SilentlyContinue
  \$copied = \$false
  for (\$attempt = 1; \$attempt -le 20; \$attempt++) {
    try {
      Copy-Item -Path (Join-Path '${_psQuote(sourcePath)}' '*') -Destination '${_psQuote(installPath)}' -Recurse -Force
      \$copied = \$true
      break
    } catch {
      if (\$attempt -eq 20) { throw }
      Start-Sleep -Milliseconds 500
    }
  }
  if (-not \$copied) { throw 'LifeOS executable is still in use' }
  Add-Content -LiteralPath \$log -Value 'update copied'
  Start-Process -FilePath '${_psQuote(executablePath)}' -WorkingDirectory '${_psQuote(installPath)}'
  Add-Content -LiteralPath \$log -Value 'restarted'
} catch {
  Add-Content -LiteralPath \$log -Value ("update failed: " + \$_.Exception.Message)
  Start-Process -FilePath '${_psQuote(executablePath)}' -WorkingDirectory '${_psQuote(installPath)}'
}
''';
}

String _psQuote(String value) => value.replaceAll("'", "''");

class PreparedUpdate {
  const PreparedUpdate({required this.packagePath, this.updaterPath});

  final String packagePath;
  final String? updaterPath;
}
