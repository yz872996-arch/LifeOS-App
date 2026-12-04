/// 构建信息。
///
/// 版本号统一从运行时的 PackageInfo 读取，和安装包保持一致；
/// 这里只保留 CI 注入的短提交号，用来确认装的是哪一次构建。
const String kBuildSha = String.fromEnvironment(
  'BUILD_SHA',
  defaultValue: 'local',
);
