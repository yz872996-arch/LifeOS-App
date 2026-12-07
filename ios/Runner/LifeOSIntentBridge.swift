import Flutter
import Foundation
import UIKit

/// Bridges App Intents and deep links into the running Flutter engine.
///
/// App Intents never carry a token. They only enqueue an action and open the
/// app; Flutter executes it with the current signed-in session.
final class LifeOSIntentBridge {
  static let shared = LifeOSIntentBridge()

  private static let pendingKey = "lifeos.pending_system_intent"
  private var channel: FlutterMethodChannel?

  private init() {}

  func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "lifeos/intents",
      binaryMessenger: registrar.messenger()
    )
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "consumePending":
        result(Self.shared.consumePending())
      case "ready":
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func open(action: String, milliliters: Int? = nil) {
    var payload: [String: Any] = ["action": action]
    if let milliliters {
      payload["milliliters"] = max(50, min(milliliters, 2000))
    }
    UserDefaults.standard.set(payload, forKey: Self.pendingKey)
    deliver(payload)
    // AppIntent 本身设置了 openAppWhenRun，会由系统把 App 带到前台。
    // 这里再 open 同一个 deep link 会让运行中的 App 收到两次 perform，
    // 「记录喝水」就会被重复记账。
  }

  @discardableResult
  func handle(url: URL) -> Bool {
    guard url.scheme?.lowercased() == "lifeos" else { return false }
    let route = (url.host ?? "").lowercased()
    let path = url.path.lowercased()
    let action: String
    if route == "today" || path == "/today" {
      action = "openToday"
    } else if route == "intent" && path.contains("sync-health") {
      action = "syncHealth"
    } else if route == "intent" && path.contains("record-water") {
      action = "recordWater"
    } else {
      return false
    }

    var payload: [String: Any] = ["action": action]
    if action == "recordWater" {
      let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
      let raw = components?.queryItems?
        .first(where: { $0.name == "ml" })?
        .value
      payload["milliliters"] = max(50, min(Int(raw ?? "") ?? 250, 2000))
    }
    UserDefaults.standard.set(payload, forKey: Self.pendingKey)
    deliver(payload)
    return true
  }

  private func deliver(_ payload: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.channel?.invokeMethod("perform", arguments: payload)
    }
  }

  private func consumePending() -> [String: Any]? {
    let defaults = UserDefaults.standard
    let value = defaults.dictionary(forKey: Self.pendingKey)
    defaults.removeObject(forKey: Self.pendingKey)
    return value
  }

}
