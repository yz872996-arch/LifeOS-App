import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/config/app_config.dart';
import '../domain/device.dart';
import '../domain/user_profile.dart';

final serverUrlProvider = NotifierProvider<ServerUrlController, String>(
  ServerUrlController.new,
);

class ServerUrlController extends Notifier<String> {
  @override
  String build() {
    ref.keepAlive();
    if (AppConfig.forceBaseUrl) return AppConfig.defaultBaseUrl;
    return ref.watch(tokenStoreProvider).cachedServerUrl ??
        AppConfig.defaultBaseUrl;
  }

  /// 配对成功后由会话层直接写入，避免重复落盘。
  void applyLoaded(String url) {
    state = ApiClient.normalizeBaseUrl(url);
  }

  Future<void> save(String url) async {
    final normalized = ApiClient.normalizeBaseUrl(url);
    await ref.read(tokenStoreProvider).saveServerUrl(normalized);
    state = normalized;
  }
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(
    baseUrl: ref.watch(serverUrlProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
  ref.onDispose(client.close);
  return client;
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref),
);

class PairResult {
  const PairResult({
    required this.token,
    required this.device,
    required this.baseUrl,
  });

  final String token;
  final Device device;
  final String baseUrl;
}

class SessionResult {
  const SessionResult({
    required this.token,
    required this.device,
    required this.user,
    required this.baseUrl,
    this.family,
  });

  final String token;
  final Device device;
  final UserProfile user;
  final FamilyInfo? family;
  final String baseUrl;
}

class AuthSnapshot {
  const AuthSnapshot({required this.device, required this.user, this.family});

  final Device device;
  final UserProfile user;
  final FamilyInfo? family;
}

class InviteCodeResult {
  const InviteCodeResult({required this.code, required this.expiresAt});

  final String code;
  final DateTime? expiresAt;
}

class FamilySnapshot {
  const FamilySnapshot({required this.family, required this.members});

  final FamilyInfo family;
  final List<FamilyMember> members;
}

class JoinTicket {
  const JoinTicket({
    required this.token,
    required this.requestId,
    required this.pollSecret,
    required this.expiresAt,
    required this.pollInterval,
    required this.baseUrl,
  });

  final String token;
  final String requestId;
  final String pollSecret;
  final DateTime expiresAt;
  final Duration pollInterval;
  final String baseUrl;
}

class JoinPollResult {
  const JoinPollResult({required this.status, this.device});

  final String status;
  final Device? device;
}

class AuthRepository {
  AuthRepository(this._ref);

  final Ref _ref;

  Future<PairResult> pair({
    required String baseUrl,
    required String code,
    required String deviceName,
    required String platform,
  }) async {
    final normalized = ApiClient.normalizeBaseUrl(baseUrl);
    final client = ApiClient(baseUrl: normalized);
    try {
      final json = await client.postJson(
        '/api/v1/auth/pair',
        data: {'code': code, 'device_name': deviceName, 'platform': platform},
        authenticated: false,
      );
      final token = (json['token'] ?? '').toString();
      final deviceJson = json['device'];
      if (token.isEmpty || deviceJson is! Map) {
        throw const ApiFailure(ApiFailureKind.badResponse, '配对响应不完整，请确认服务器版本');
      }
      return PairResult(
        token: token,
        device: Device.fromJson(Map<String, dynamic>.from(deviceJson)),
        baseUrl: normalized,
      );
    } finally {
      client.close();
    }
  }

  Future<SessionResult> login({
    required String baseUrl,
    required String username,
    required String password,
    required String deviceName,
    required String platform,
  }) async {
    final normalized = ApiClient.normalizeBaseUrl(baseUrl);
    final client = ApiClient(baseUrl: normalized);
    try {
      final json = await client.postJson(
        '/api/v1/auth/login',
        data: {
          'username': username.trim(),
          'password': password,
          'device_name': deviceName.trim(),
          'platform': platform,
        },
        authenticated: false,
      );
      return _parseSession(json, normalized);
    } finally {
      client.close();
    }
  }

  Future<SessionResult> register({
    required String baseUrl,
    required String username,
    required String password,
    required String displayName,
    required String inviteCode,
    required String deviceName,
    required String platform,
  }) async {
    final normalized = ApiClient.normalizeBaseUrl(baseUrl);
    final client = ApiClient(baseUrl: normalized);
    try {
      final json = await client.postJson(
        '/api/v1/auth/register',
        data: {
          'username': username.trim(),
          'password': password,
          'display_name': displayName.trim(),
          'invite_code': inviteCode.trim(),
          'device_name': deviceName.trim(),
          'platform': platform,
        },
        authenticated: false,
      );
      return _parseSession(json, normalized);
    } finally {
      client.close();
    }
  }

  SessionResult _parseSession(Map<String, dynamic> json, String baseUrl) {
    final token = (json['token'] ?? '').toString();
    final deviceJson = json['device'];
    final userJson = json['user'];
    if (token.isEmpty || deviceJson is! Map || userJson is! Map) {
      throw const ApiFailure(ApiFailureKind.badResponse, '登录响应不完整，请确认服务器版本');
    }
    final familyJson = json['family'];
    return SessionResult(
      token: token,
      device: Device.fromJson(Map<String, dynamic>.from(deviceJson)),
      user: UserProfile.fromJson(Map<String, dynamic>.from(userJson)),
      family: familyJson is Map
          ? FamilyInfo.fromJson(Map<String, dynamic>.from(familyJson))
          : null,
      baseUrl: baseUrl,
    );
  }

  Future<AuthSnapshot> me() async {
    final json = await _ref.read(apiClientProvider).getJson('/api/v1/auth/me');
    final device = json['device'];
    if (device is! Map) {
      throw const ApiFailure(ApiFailureKind.badResponse, '设备信息不完整，请确认服务器版本');
    }
    final parsedDevice = Device.fromJson(Map<String, dynamic>.from(device));
    final userJson = json['user'];
    final familyJson = json['family'];
    return AuthSnapshot(
      device: parsedDevice,
      user: userJson is Map
          ? UserProfile.fromJson(Map<String, dynamic>.from(userJson))
          : UserProfile(
              id: parsedDevice.id,
              username: '',
              displayName: parsedDevice.label,
              avatar: '',
              role: parsedDevice.role,
              familyId: '',
              familyName: 'LifeOS 家庭',
            ),
      family: familyJson is Map
          ? FamilyInfo.fromJson(Map<String, dynamic>.from(familyJson))
          : null,
    );
  }

  Future<void> revoke() async {
    await _ref.read(apiClientProvider).postJson('/api/v1/auth/revoke');
  }

  Future<InviteCodeResult> createInvite({int ttlMinutes = 1440}) async {
    final json = await _ref
        .read(apiClientProvider)
        .postJson('/api/v1/family/invites', data: {'ttl_minutes': ttlMinutes});
    final code = (json['code'] ?? '').toString();
    if (code.isEmpty) {
      throw const ApiFailure(ApiFailureKind.badResponse, '服务器没有返回邀请码');
    }
    return InviteCodeResult(
      code: code,
      expiresAt: parseServerDateTime(json['expires_at']),
    );
  }

  Future<FamilySnapshot> family() async {
    final json = await _ref.read(apiClientProvider).getJson('/api/v1/family');
    final familyJson = json['family'];
    if (familyJson is! Map) {
      throw const ApiFailure(ApiFailureKind.badResponse, '家庭信息不完整');
    }
    return FamilySnapshot(
      family: FamilyInfo.fromJson(Map<String, dynamic>.from(familyJson)),
      members: (json['members'] is List ? json['members'] as List : const [])
          .whereType<Map>()
          .map((item) => FamilyMember.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false),
    );
  }

  Future<UserProfile> updateProfile({
    String? displayName,
    String? avatar,
  }) async {
    final json = await _ref
        .read(apiClientProvider)
        .patchJson(
          '/api/v1/user/profile',
          data: {'display_name': ?displayName, 'avatar': ?avatar},
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 30),
        );
    final userJson = json['user'];
    if (userJson is! Map) {
      throw const ApiFailure(ApiFailureKind.badResponse, '用户资料更新响应不完整');
    }
    return UserProfile.fromJson(Map<String, dynamic>.from(userJson));
  }

  Future<JoinTicket> requestJoin({
    required String baseUrl,
    required String deviceName,
    required String platform,
  }) async {
    final normalized = ApiClient.normalizeBaseUrl(baseUrl);
    final token = _newDeviceToken();
    final tokenHash = sha256.convert(utf8.encode(token)).toString();
    final client = ApiClient(baseUrl: normalized);
    try {
      final json = await client.postJson(
        '/api/v1/auth/join',
        data: {
          'device_name': deviceName,
          'platform': platform,
          'token_hash': tokenHash,
        },
        authenticated: false,
      );
      final requestId = (json['request_id'] ?? '').toString();
      final pollSecret = (json['poll_secret'] ?? '').toString();
      final expiresAt = parseServerDateTime(json['expires_at']);
      if (requestId.isEmpty || pollSecret.isEmpty || expiresAt == null) {
        throw const ApiFailure(ApiFailureKind.badResponse, '服务器没有返回完整的加入申请');
      }
      final parsedSeconds = int.tryParse(
        '${json['poll_interval_seconds'] ?? 2}',
      );
      final seconds = (parsedSeconds ?? 2).clamp(1, 10);
      return JoinTicket(
        token: token,
        requestId: requestId,
        pollSecret: pollSecret,
        expiresAt: expiresAt,
        pollInterval: Duration(seconds: seconds),
        baseUrl: normalized,
      );
    } finally {
      client.close();
    }
  }

  Future<JoinPollResult> joinStatus({
    required String baseUrl,
    required String requestId,
    required String pollSecret,
  }) async {
    final client = ApiClient(baseUrl: ApiClient.normalizeBaseUrl(baseUrl));
    try {
      final json = await client.postJson(
        '/api/v1/auth/join/status',
        data: {'request_id': requestId, 'poll_secret': pollSecret},
        authenticated: false,
      );
      final status = (json['status'] ?? '').toString();
      final deviceJson = json['device'];
      return JoinPollResult(
        status: status,
        device: deviceJson is Map
            ? Device.fromJson(Map<String, dynamic>.from(deviceJson))
            : null,
      );
    } finally {
      client.close();
    }
  }

  String _newDeviceToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return 'los_${base64UrlEncode(bytes).replaceAll('=', '')}';
  }
}

/// 服务端历史版本返回 `YYYY-MM-DD HH:MM:SS`，没有时区，那是**服务器**本地
/// 时间（Asia/Shanghai）。按本机时区解释会在跨时区设备上把邀请码和加入
/// 申请的过期时间算偏几个小时，所以这里按服务器偏移还原成绝对时间。
///
/// 新版本带 `Z` 或 `+08:00` 之类偏移量，直接按绝对时间解析。
const Duration serverUtcOffset = Duration(hours: 8);

final RegExp _explicitZone = RegExp(r'(?:[Zz]|[+-]\d{2}:?\d{2})$');

DateTime? parseServerDateTime(Object? value) {
  final text = (value ?? '').toString().trim().replaceFirst(' ', 'T');
  if (text.isEmpty) return null;
  final parsed = DateTime.tryParse(text);
  if (parsed == null) return null;
  if (_explicitZone.hasMatch(text)) return parsed.toLocal();
  // 无时区：先当作 UTC 读数，再减掉服务器偏移，得到真正的时刻。
  final wallClock = DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
    parsed.millisecond,
    parsed.microsecond,
  );
  return wallClock.subtract(serverUtcOffset).toLocal();
}
