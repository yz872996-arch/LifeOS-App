import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/updates/domain/client_release.dart';
import 'package:lifeos_app/features/updates/domain/release_download.dart';

void main() {
  test('版本号先比较语义版本，再比较构建号', () {
    final release = ClientRelease.fromJson({
      'platform': 'windows',
      'version': '1.2.0',
      'build': 8,
      'file': 'LifeOS-1.2.0.zip',
      'sha256': List.filled(64, 'a').join(),
      'size': 1024,
      'download_url': '/api/v1/releases/windows/LifeOS-1.2.0.zip',
    });

    expect(compareClientVersions('1.1.9', 99, release), greaterThan(0));
    expect(compareClientVersions('1.2.0', 7, release), greaterThan(0));
    expect(compareClientVersions('1.2.0', 8, release), 0);
    expect(compareClientVersions('1.3.0', 1, release), lessThan(0));
  });

  test('升级包路径不能逃出下载目录', () {
    expect(
      () => ClientRelease.fromJson({
        'platform': 'windows',
        'version': '1.2.0',
        'file': r'..\outside.zip',
        'sha256': List.filled(64, 'a').join(),
        'download_url': '/api/v1/releases/windows/LifeOS-1.2.0.zip',
      }),
      throwsFormatException,
    );
  });

  test('只在 LifeOS 同源服务器上下载时携带设备令牌', () {
    expect(
      shouldAuthenticateReleaseDownload(
        'http://192.168.1.10:8000',
        'http://192.168.1.10:8000/api/v1/releases/file.zip',
      ),
      isTrue,
    );
    expect(
      shouldAuthenticateReleaseDownload(
        'http://192.168.1.10:8000',
        'https://downloads.example.com/file.zip',
      ),
      isFalse,
    );
    expect(
      shouldAuthenticateReleaseDownload(
        'http://192.168.1.10:8000',
        '/api/v1/releases/file.zip',
      ),
      isFalse,
    );
  });

  test('更新下载地址只接受 http 与 https', () {
    expect(
      resolveReleaseDownloadUrl(
        'http://192.168.1.10:8000',
        '/api/v1/releases/file.zip',
      ),
      'http://192.168.1.10:8000/api/v1/releases/file.zip',
    );
    expect(
      () => resolveReleaseDownloadUrl(
        'http://192.168.1.10:8000',
        'file:///C:/Windows/System32/calc.exe',
      ),
      throwsFormatException,
    );
  });
}
