# iOS 开发环境（这台 Mac）

这台机器上的 iOS 侧环境是怎么装起来的、怎么用、边界在哪。换机器时照这份重建。

## 1. 机器与路径

| 项 | 位置 |
|---|---|
| macOS | 15.8.3 Sequoia（Intel） |
| Xcode | 26.6 (17F113)，`/Volumes/Data/Apps/Xcode.app` |
| `/Applications/Xcode.app` | 指向上面那个目录的符号链接 |
| 模拟器运行时 | iOS 26.5 |
| Flutter | 3.50.2，`~/dev/flutter` → `/Volumes/Data/Dev/flutter` |
| pub cache | `/Volumes/Data/Caches/pub-cache` |
| CocoaPods | 1.17.0，`~/gems/bin/pod` |

## 2. 为什么 CocoaPods 要特殊装

三条路都试过，只有第三条通：

1. **系统 Ruby 2.6** — 不通。macOS 15 已经不再自带 Ruby 头文件，`ruby -rrbconfig` 指向的路径根本不存在，编译原生扩展必失败（`nkf: No rule to make target .../ruby/config.h`）。
2. **Homebrew `ruby` formula** — 不通。Intel + Sequoia 是 Tier 3，没有任何 x86_64 bottle，只能从源码编译，还会连带拉 LLVM 和 Rust。
3. **Homebrew vendored portable Ruby** — 通。这是 Homebrew 自己用的 Ruby 4.0.10，x86_64、带头文件，直接拿来装 gem 即可。

安装命令（已执行过，仅换机器时需要）：

```bash
PR=~/homebrew/Library/Homebrew/vendor/portable-ruby/current
export GEM_HOME=~/gems GEM_PATH=~/gems
export PATH="$PR/bin:$HOME/gems/bin:$PATH"
$PR/bin/gem install cocoapods --no-document --bindir ~/gems/bin
```

`~/.zshrc` 里已经有对应的 `GEM_HOME` / `GEM_PATH` / `PATH`，新开终端就会生效。

## 3. 日常命令

```bash
cd ~/dev/LifeOS-App/app
flutter run -d "iPhone 17"
```

- 冷编译约 6.5 分钟（Xcode 在机械盘上）
- 增量热重载十几秒
- `pod` 只在这一步被 Flutter 自动调用，不需要手动跑

模拟器管理：

```bash
xcrun simctl list devices available
xcrun simctl boot "iPhone 17"
open -a Simulator
xcrun simctl shutdown all
```

## 4. 命令行代理

Clash 的系统代理是 `127.0.0.1:7877`，但 `curl` / `gem` / `pod` / `pub` 都不读 macOS 的系统代理设置，直连 GitHub 会超时。需要下载东西时先执行：

```bash
export http_proxy=http://127.0.0.1:7877 https_proxy=http://127.0.0.1:7877
```

参考：`github.com` 直连超时，`api.github.com` 和 `ssh.github.com:443` 可用。

### 依赖源

`pubspec.lock` 里的源是 `https://pub.flutter-io.cn`。不设 `PUB_HOSTED_URL` 直接跑 `flutter pub get`，会把 lock 里一百多行 URL 全部改写成 `pub.dev`，产生毫无意义的 diff：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
```

## 5. 磁盘预算

- APFS 容器 82 GiB，装完 Xcode + 模拟器后剩约 11 GiB
- 一轮完整构建（Pods + build 产物）约吃 4 GB
- 收工或换分支前清理：

```bash
cd ~/dev/LifeOS-App/app
flutter clean
rm -rf ios/Pods
```

`ios/Podfile.lock` 应该提交；`ios/Pods/` 不提交。

## 6. 真机装包

- 两台手机都是 iOS 27，Xcode 26.6 的 device support 到不了，所以**不能** `flutter run` 到真机
- 本地开发只在模拟器里做
- 真机装包走：GitHub Actions 出 IPA → Sideloadly 签名安装
- 免费 Apple ID 的证书 7 天过期，付费开发者账号 1 年

## 7. 这台机器的天花板

| 项 | 上限 |
|---|---|
| macOS | Sequoia 15.x（不在 Tahoe 支持列表） |
| Xcode | 26.6 |
| iOS SDK | 26.x，编不了 iOS 27 SDK |
| App Store 提交 | 约 2028 年春季之后会因 SDK 过旧被拒（自用无影响） |

能跑 Tahoe 的 Intel 机型只有四个：MacBook Pro 16" 2019、MacBook Pro 13" 2020 四口、iMac 27" 2020、Mac Pro 2019。换机时的首选是 Apple Silicon。

## 8. 换机器时的步骤

1. 确认新机器的 macOS 能到 26.6+（Tahoe）
2. 装 Xcode 27，不需要第 2 节那套 portable Ruby（arm64 有 brew bottle）
3. 恢复 `~/.zshrc` 与 Flutter SDK 路径
4. 重新 `flutter pub get` + `pod install`

## 9. 排障

| 现象 | 处理 |
|---|---|
| `pod: command not found` | 新开终端，或 `source ~/.zshrc` |
| `flutter doctor` 报 CocoaPods not installed | 检查 `PATH` 里有 `~/gems/bin` |
| 编译卡在 `Running pod install` | 先看磁盘剩余空间 |
| 模拟器黑屏 | `xcrun simctl shutdown all` 后重开 Simulator |
| 下载依赖超时 | 按第 4 节设代理 |
