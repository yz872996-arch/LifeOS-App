import AppIntents
import Foundation

@available(iOS 16.0, *)
struct LifeOSSyncHealthIntent: AppIntent {
  static var title: LocalizedStringResource = "同步健康"
  static var description = IntentDescription("读取本机健康数据，并用当前登录账号完成一次同步。")
  static var openAppWhenRun = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    await MainActor.run {
      LifeOSIntentBridge.shared.open(action: "syncHealth")
    }
    return .result(dialog: "正在同步健康数据")
  }
}

@available(iOS 16.0, *)
struct LifeOSRecordWaterIntent: AppIntent {
  static var title: LocalizedStringResource = "记录喝水"
  static var description = IntentDescription("把一次饮水量记到今天。")
  static var openAppWhenRun = true

  @Parameter(
    title: "毫升",
    default: 250,
    inclusiveRange: (lowerBound: 50, upperBound: 2000)
  )
  var milliliters: Int

  init() {
    milliliters = 250
  }

  init(milliliters: Int) {
    self.milliliters = milliliters
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    await MainActor.run {
      LifeOSIntentBridge.shared.open(
        action: "recordWater",
        milliliters: milliliters
      )
    }
    return .result(dialog: "正在记录 \(milliliters) 毫升")
  }
}

@available(iOS 16.0, *)
struct LifeOSOpenTodayIntent: AppIntent {
  static var title: LocalizedStringResource = "打开今日"
  static var description = IntentDescription("打开 LifeOS 的今日概览。")
  static var openAppWhenRun = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    await MainActor.run {
      LifeOSIntentBridge.shared.open(action: "openToday")
    }
    return .result(dialog: "正在打开今日概览")
  }
}

@available(iOS 16.0, *)
struct LifeOSAppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: LifeOSSyncHealthIntent(),
      phrases: [
        "用 \(.applicationName) 同步健康",
        "\(.applicationName) 同步健康",
      ],
      shortTitle: "同步健康",
      systemImageName: "heart.text.square"
    )
    AppShortcut(
      intent: LifeOSRecordWaterIntent(),
      phrases: [
        "用 \(.applicationName) 记喝水",
        "\(.applicationName) 记录喝水",
      ],
      shortTitle: "记录喝水",
      systemImageName: "drop.fill"
    )
    AppShortcut(
      intent: LifeOSOpenTodayIntent(),
      phrases: [
        "用 \(.applicationName) 打开今日",
        "\(.applicationName) 今日概览",
      ],
      shortTitle: "打开今日",
      systemImageName: "sun.max.fill"
    )
  }

  static var shortcutTileColor: ShortcutTileColor = .blue
}
