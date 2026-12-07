# LifeOS App 交接说明

> 用途：把 Windows 上的开发上下文交接给 macOS 上的新会话。
> 新会话开始前请先完整读一遍本文件，再读一遍 `git status` 和 `git diff`。

## 一、仓库与版本

| 项 | 值 |
|---|---|
| 仓库路径（Windows） | `D:\dev\lifeos_app\app` |
| 分支 | `main`（跟踪 `origin/main`） |
| HEAD | `ea57865 Keep missing trend days empty, fix version label and scrollable sheets` |
| 版本号 | `pubspec.yaml` 为 `1.3.1+16` |
| 远程 | `https://github.com/yz872996-arch/LifeOS-App.git` |

## 二、必须遵守的约束

1. **用户没有再次明确确认前，不要构建任何产物**：不打 IPA、不打 APK、不打 Windows EXE。
2. **不要 checkout / reset / stash / 丢弃工作区改动**。当前 7 个文件是未提交的有效修改。
3. 迁移代码时**排除** `.dart_tool/` 和 `build/`，这两个目录可以重新生成。
4. iOS 免费签名（Personal Team）有 7 天过期限制，HealthKit 后台交付可能不可用，这是已知前提，不属于 bug。

## 三、未提交的 7 个文件（必须一起保留）

```
M lib/app/app.dart
M lib/core/ui/detail_scaffold.dart
M lib/features/dashboard/application/overview_controller.dart
M lib/features/dashboard/presentation/metric_detail_screen.dart
M test/known_issues_test.dart
M test/metric_detail_loading_test.dart
M test/ui_layout_test.dart
```

合计 `+248 / -68`。三组改动分别对应下面三个已修复问题。

### 1. 详情页转场时背景卡在上一页半屏

- `lib/core/ui/detail_scaffold.dart`：`Scaffold` 的 body 改成 `Stack`，最底层铺一个不透明的 `DetailBackdrop`。
- `lib/features/dashboard/presentation/metric_detail_screen.dart`：翻转转场最底层同样铺底色。
- 所有共用 `DetailScaffold` 的详情页都受益，不只是指标详情。

### 2. 打开 App 刷新慢

- `lib/app/app.dart`：首轮刷新后额外在 3 秒、9 秒、20 秒补三次后台刷新，用来接住快捷指令/Marrow 延迟推上来的数据；用户在查看历史日期时跳过。
- `lib/features/dashboard/application/overview_controller.dart`：`refresh()` 新增 `background` 参数；“正在刷新”最短显示时间从 420ms 调整为 280ms。
- 首屏仍然是“缓存先展示、网络结果后替换”，不要改成阻塞式全屏加载。

### 3. 什么都没做就提示连接超时

- `overview_controller.dart`：新增 `_unreachableStreak`，后台刷新连续 3 次不可达才弹离线提示；手动刷新仍然立即报错；任意成功请求清零计数。
- 启动补刷新、回前台刷新、退避重试统一走 `background: true`。

## 四、验证结果（在 Windows 上最后一次运行）

```
flutter analyze   -> No issues found
flutter test      -> 165 项全部通过
```

对应新增测试片段在 `test/known_issues_test.dart`、`test/metric_detail_loading_test.dart`、`test/ui_layout_test.dart`。

换到 macOS 后需要重跑这两条命令确认环境一致性，结果不一致要单独排查，不要直接改业务代码。

## 五、macOS 工具链安装（Intel 机器）

用户机器：Intel i5-13400F + RTX 5060 8GB + 32GB DDR5，macOS Sequoia 15.3 装在 256GB NVMe 的 81.69GB 分区上。

```bash
# 1. Flutter：Intel Mac 必须下 x64 版，不要 arm64
mkdir -p ~/dev
# 从 https://docs.flutter.dev/release/archive 下载 flutter_macos_x64_*.zip
cd ~/dev && unzip ~/Downloads/flutter_macos_x64_*.zip
export PATH="$HOME/dev/flutter/bin:$PATH"
flutter --version
flutter doctor

# 2. CocoaPods
brew install cocoapods

# 3. Xcode：App Store 安装后至少启动一次，接受许可
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch
```

`flutter doctor` 重点看三项：Xcode、CocoaPods、已连接的 iPhone（信任设备并开启开发者模式）。

## 六、驱动与系统风险（非常重要）

- 用户通过 NullMoth 安装了 NVIDIA 驱动，实现 Metal 3 支持。它不是苹果官方驱动，而是 `NVMTLDriver`（Metal → Vulkan/NVK + Nouveau 开源栈）。
- **驱动与 macOS 版本强绑定**：不要随意升级 macOS，升级前先确认该驱动是否支持新版本。
- 必须保留：`E:\NullMoth` 安装包、`uninstall.sh`、macOS 安装 U 盘。其中 `E:` 盘现在是 macOS 安装盘，里面原有的 `E:\dev\flutter`、`E:\dev\pub-cache` 已经不存在。
- 因此 Windows 上的 Flutter 工具链目前不可用，PATH 仍指向已失效的 `E:\dev\flutter\bin`。后续开发在 macOS 上进行。

## 七、代码迁移方式（二选一）

### 方案 A（推荐）：提交后 push，再 clone

```bash
cd /d/dev/lifeos_app/app   # Windows 侧
git add -A
git commit -m "Fix detail backdrop, startup refresh cadence, background offline notice"
git push origin main

# macOS 侧
mkdir -p ~/dev && cd ~/dev
git clone https://github.com/yz872996-arch/LifeOS-App.git
cd LifeOS-App/app
flutter pub get
```

### 方案 B：U 盘拷贝

- macOS 默认**只能读不能写 NTFS**，不要直接在 `D:` 盘目录里编译。
- 用 exFAT 格式的 U 盘拷贝整个 `app` 目录，**排除 `.dart_tool` 和 `build`**。
- 复制到 APFS 家目录（例如 `~/dev/LifeOS-App/app`）后再 `flutter pub get`。

无论哪种方式，迁移后先确认 7 个文件的内容和哈希与源一致，再继续开发。

## 八、迁移后在 macOS 上的第一条命令序列

```bash
cd ~/dev/LifeOS-App/app
flutter pub get
flutter analyze
flutter test
open ios/Runner.xcworkspace    # 或者 flutter run -d <iPhone 设备 ID>
```

Xcode 里需要：选择 Personal Team、把 Bundle ID 改成未被占用的唯一值、确认 HealthKit capability 的实际可用性（免费账号可能被拒）。

## 九、后端与部署（不在本仓库）

- Windows 上还有服务端 `D:\LifeOS-server`，本仓库只包含 Flutter 客户端。
- 服务端当前状态的上下文（Marrow 推送、令牌、swap 脚本、健康数据接口）在 Windows 侧的对话记录里，本次不迁移。
- 如果后续要改服务端，需要单独在 Windows 上继续，或者把服务端也纳入迁移范围。

## 十、用户当前关注点

1. 三端（iOS / Android / Windows）功能保持一致。
2. 概览页数据刷新要快、要有刷新动画、不能动不动提示连接超时。
3. 详情页（AI 建议）加载要快、要有加载动画。
4. 心率、压力值（基于 HRV 的中文评估）要正确展示。
5. 改完必须实际检查，再等用户确认后才允许打包。
