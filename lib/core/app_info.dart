/// 构建信息。
///
/// 设置页会展示版本号和 CI 注入的短提交号，用来确认手机上安装的到底是哪一次构建。
const String kAppVersion = '1.2.4 (10)';
const String kBuildSha = String.fromEnvironment(
  'BUILD_SHA',
  defaultValue: 'local',
);
