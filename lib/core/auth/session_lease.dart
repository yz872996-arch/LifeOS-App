import 'package:flutter/foundation.dart';

/// 一次异步操作发起时所属的账号会话。
///
/// [epoch] 在登录、退出和切换服务器时递增；[tokenHash] 绑定具体凭证。
/// 异步操作返回后必须用 [sameSession] 或 [sharesCredential] 校验，
/// 不能只比较账号展示信息。
@immutable
class SessionLease {
  const SessionLease({
    required this.epoch,
    required this.scope,
    required this.serverUrl,
    required this.signedIn,
    required this.userId,
    required this.tokenHash,
  });

  const SessionLease.anonymous({this.epoch = 0})
    : scope = 'local|anonymous',
      serverUrl = 'local',
      signedIn = false,
      userId = null,
      tokenHash = null;

  final int epoch;
  final String scope;
  final String serverUrl;
  final bool signedIn;
  final String? userId;
  final String? tokenHash;

  /// 只有拿到服务端用户 ID 后，才允许读写账号级磁盘数据。
  bool get hasResolvedIdentity =>
      signedIn && userId?.isNotEmpty == true && tokenHash?.isNotEmpty == true;

  /// 完全相同的会话租约，用于资料更新、概览和页面状态。
  bool sameSession(SessionLease other) {
    return epoch == other.epoch &&
        scope == other.scope &&
        serverUrl == other.serverUrl &&
        userId == other.userId &&
        tokenHash == other.tokenHash;
  }

  /// 登录凭证一致。用于 `/auth/me` 把缺失的用户 ID 补全后仍能落盘。
  bool sharesCredential(SessionLease other) {
    return epoch == other.epoch &&
        serverUrl == other.serverUrl &&
        tokenHash == other.tokenHash;
  }

  @override
  bool operator ==(Object other) {
    return other is SessionLease && sameSession(other);
  }

  @override
  int get hashCode =>
      Object.hash(epoch, scope, serverUrl, userId, tokenHash, signedIn);

  @override
  String toString() =>
      'SessionLease(epoch: $epoch, scope: $scope, signedIn: $signedIn)';
}
