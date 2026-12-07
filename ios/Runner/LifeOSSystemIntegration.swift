import ActivityKit
import Flutter
import Foundation
import WidgetKit

enum LifeOSWidgetShared {
  static let appGroup = "group.com.lifeos.lifeosApp"
  static let snapshotKey = "lifeos.widget.snapshot"

  static var sharedDefaults: UserDefaults? {
    guard FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroup
    ) != nil else {
      return nil
    }
    return UserDefaults(suiteName: appGroup)
  }

  static var appGroupAvailable: Bool {
    sharedDefaults != nil
  }
}

final class LifeOSSystemIntegration {
  static let shared = LifeOSSystemIntegration()

  private var widgetChannel: FlutterMethodChannel?
  private var liveActivityChannel: FlutterMethodChannel?

  private init() {}

  func register(with registrar: FlutterPluginRegistrar) {
    let widgets = FlutterMethodChannel(
      name: "lifeos/widgets",
      binaryMessenger: registrar.messenger()
    )
    widgetChannel = widgets
    widgets.setMethodCallHandler { call, result in
      switch call.method {
      case "publish":
        let args = call.arguments as? [String: Any] ?? [:]
        Self.publishWidget(args: args)
        result(nil)
      case "clear":
        LifeOSWidgetShared.sharedDefaults?.removeObject(
          forKey: LifeOSWidgetShared.snapshotKey
        )
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      case "status":
        result([
          "supported": true,
          "app_group_available": LifeOSWidgetShared.appGroupAvailable,
        ])
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let live = FlutterMethodChannel(
      name: "lifeos/live_activity",
      binaryMessenger: registrar.messenger()
    )
    liveActivityChannel = live
    live.setMethodCallHandler { call, result in
      guard #available(iOS 16.2, *) else {
        if call.method == "status" {
          result(["supported": false, "active": false])
        } else {
          result(FlutterError(
            code: "unavailable",
            message: "当前系统不支持实时活动",
            details: nil
          ))
        }
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "status":
        result([
          "supported": true,
          "enabled": ActivityAuthorizationInfo().areActivitiesEnabled,
          "active": !Activity<LifeOSEnergyAttributes>.activities.isEmpty,
        ])
      case "publish":
        Task {
          do {
            try await Self.publishLiveActivity(args: args)
            await MainActor.run { result(nil) }
          } catch {
            await MainActor.run {
              result(FlutterError(
                code: "live_activity_failed",
                message: error.localizedDescription,
                details: nil
              ))
            }
          }
        }
      case "end":
        Task {
          await Self.endLiveActivity()
          await MainActor.run { result(nil) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func snapshot(args: [String: Any]) -> LifeOSWidgetSnapshot {
    func number(_ key: String) -> Double {
      (args[key] as? NSNumber)?.doubleValue ?? 0
    }
    return LifeOSWidgetSnapshot(
      steps: number("steps"),
      remainingKcal: number("remaining_kcal"),
      targetKcal: number("target_kcal"),
      intakeKcal: number("intake_kcal"),
      burnedKcal: number("burned_kcal"),
      updatedAt: Date()
    )
  }

  private static func publishWidget(args: [String: Any]) {
    let snapshot = snapshot(args: args)
    if let defaults = LifeOSWidgetShared.sharedDefaults,
       let data = try? JSONEncoder().encode(snapshot) {
      defaults.set(data, forKey: LifeOSWidgetShared.snapshotKey)
    }
    WidgetCenter.shared.reloadAllTimelines()
  }

  @available(iOS 16.2, *)
  private static func publishLiveActivity(args: [String: Any]) async throws {
    guard args["enabled"] as? Bool == true else {
      await endLiveActivity()
      return
    }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      throw NSError(
        domain: "LifeOS",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "系统已关闭实时活动"]
      )
    }
    let snapshot = snapshot(args: args)
    let state = LifeOSEnergyAttributes.ContentState(
      remainingKcal: snapshot.remainingKcal,
      targetKcal: snapshot.targetKcal,
      intakeKcal: snapshot.intakeKcal,
      burnedKcal: snapshot.burnedKcal
    )
    let content = ActivityContent(
      state: state,
      staleDate: Date().addingTimeInterval(15 * 60)
    )
    if let current = Activity<LifeOSEnergyAttributes>.activities.first {
      await current.update(content)
      return
    }
    _ = try Activity.request(
      attributes: LifeOSEnergyAttributes(startedAt: Date()),
      content: content,
      pushType: nil
    )
  }

  @available(iOS 16.2, *)
  private static func endLiveActivity() async {
    for activity in Activity<LifeOSEnergyAttributes>.activities {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }
}
