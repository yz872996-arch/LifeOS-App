import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/updates/domain/client_release.dart';
import 'package:lifeos_app/features/updates/domain/release_download.dart';
import 'package:lifeos_app/features/updates/domain/release_signature.dart';

void main() {
  final placeholderSignature = base64Encode(List.filled(64, 0));

  test('版本号先比较语义版本，再比较构建号', () {
    final release = ClientRelease.fromJson({
      'platform': 'windows',
      'version': '1.2.0',
      'build': 8,
      'file': 'LifeOS-1.2.0.zip',
      'sha256': List.filled(64, 'a').join(),
      'size': 1024,
      'download_url': '/api/v1/releases/windows/LifeOS-1.2.0.zip',
      'signature': placeholderSignature,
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
        'signature': placeholderSignature,
      }),
      throwsFormatException,
    );
  });

  test('升级清单签名覆盖包身份与下载地址', () async {
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    final unsigned = <String, dynamic>{
      'platform': 'windows',
      'version': '1.2.0',
      'build': 8,
      'notes': 'signed release',
      'file': 'LifeOS-1.2.0.zip',
      'sha256': List.filled(64, 'a').join(),
      'size': 1024,
      'download_url': '/api/v1/releases/windows/LifeOS-1.2.0.zip',
      'mandatory': false,
      'signature': placeholderSignature,
    };
    final release = ClientRelease.fromJson(unsigned);
    final signature = await algorithm.sign(
      utf8.encode(canonicalReleasePayload(release)),
      keyPair: keyPair,
    );
    final signedJson = {
      ...unsigned,
      'signature': base64Encode(signature.bytes),
    };
    final signed = ClientRelease.fromJson(signedJson);

    expect(
      await verifyReleaseSignature(
        signed,
        publicKeyBase64: base64Encode(publicKey.bytes),
      ),
      isTrue,
    );
    expect(
      await verifyReleaseSignature(
        ClientRelease.fromJson({
          ...signedJson,
          'sha256': List.filled(64, 'b').join(),
        }),
        publicKeyBase64: base64Encode(publicKey.bytes),
      ),
      isFalse,
    );
    expect(await verifyReleaseSignature(signed, publicKeyBase64: ''), isFalse);
  });

  test('Dart 能验证生产签名脚本生成的清单', () async {
    final release = ClientRelease.fromJson({
      'platform': 'windows',
      'version': '1.2.3',
      'build': 9,
      'mandatory': false,
      'notes': 'test',
      'file': 'LifeOS-test.zip',
      'sha256':
          'd1e9052f80dea5b2e4f04fc35d45908b6749033a1edcb4bc14e17aee84be196d',
      'signature': 'HDkUbuBZT2YSZb+6GNxO2dJqkEaDCkgWytMzQjXUZHxqMxsVQT3lw684/TbTxnhDZEqjS4FLGLOo8UoJQ6pDAw==',
      'size': 19,
      'download_url': '/api/v1/releases/windows/LifeOS-test.zip',
    });

    expect(
      await verifyReleaseSignature(
        release,
        publicKeyBase64: 'qQbc3yb6kMMCQhF53sckbsRsJcmEamALr75+Jjk5AQw=',
      ),
      isTrue,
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
