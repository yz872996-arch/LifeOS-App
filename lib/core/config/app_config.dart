/// 构建期配置。生产包通过 --dart-define=API_BASE_URL=https://... 覆盖。
class AppConfig {
  const AppConfig._();

  static const defaultBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static const forceBaseUrl = bool.fromEnvironment(
    'FORCE_API_BASE_URL',
    defaultValue: false,
  );

  /// Ed25519 public key (base64) used to authenticate update manifests.
  static const updatePublicKey = String.fromEnvironment(
    'UPDATE_PUBLIC_KEY',
    defaultValue: 'y7gMJFqWbBFlhnHDTNwFEuyLjEADi6J6f8nhWGLTukI=',
  );
}
