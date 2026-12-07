import Flutter
import Foundation
import UserNotifications

final class LifeOSNotificationScheduler: NSObject, UNUserNotificationCenterDelegate {
  private static let prefix = "lifeos.reminder."
  private var channel: FlutterMethodChannel?

  func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "lifeos/local_notifications",
      binaryMessenger: registrar.messenger()
    )
    self.channel = channel
    UNUserNotificationCenter.current().delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "通知服务不可用", details: nil))
        return
      }
      switch call.method {
      case "status":
        self.currentStatus(result: result)
      case "requestPermission":
        self.requestPermission(result: result)
      case "schedule":
        let args = call.arguments as? [String: Any] ?? [:]
        self.schedule(args: args, result: result)
      case "cancelAll":
        self.cancelAll(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func currentStatus(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let status: String
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral:
        status = "authorized"
      case .denied:
        status = "denied"
      case .notDetermined:
        status = "notDetermined"
      @unknown default:
        status = "unknown"
      }
      DispatchQueue.main.async {
        result([
          "supported": true,
          "authorization": status,
          "alert": settings.alertSetting == .enabled,
          "sound": settings.soundSetting == .enabled,
        ])
      }
    }
  }

  private func requestPermission(result: @escaping FlutterResult) {
    UNUserNotificationCenter.current().requestAuthorization(
      options: [.alert, .badge, .sound]
    ) { granted, error in
      if let error {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "permission_failed",
            message: error.localizedDescription,
            details: nil
          ))
        }
        return
      }
      DispatchQueue.main.async {
        result(["granted": granted])
      }
    }
  }

  private func schedule(args: [String: Any], result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: pendingIdentifiers())

    var requests: [UNNotificationRequest] = []
    if args["water"] as? Bool == true {
      requests += dailyRequests(
        key: "water",
        times: [(9, 30), (11, 30), (13, 30), (15, 30), (17, 30), (19, 30), (21, 0)],
        title: "喝一点水",
        body: "补充水分，保持今天的饮水节奏。"
      )
    }
    if args["sedentary"] as? Bool == true {
      requests += dailyRequests(
        key: "move",
        times: [(10, 0), (12, 0), (14, 0), (16, 0), (18, 0)],
        title: "起来走一走",
        body: "离开座位活动两分钟，让心率和肩颈放松一下。"
      )
    }
    if args["backfill"] as? Bool == true {
      requests += dailyRequests(
        key: "backfill",
        times: [(21, 45)],
        title: "补记今天",
        body: "如果今天有漏记的饮水或用餐，现在补一下。"
      )
    }

    let group = DispatchGroup()
    var firstError: Error?
    for request in requests {
      group.enter()
      center.add(request) { error in
        if error != nil, firstError == nil {
          firstError = error
        }
        group.leave()
      }
    }
    group.notify(queue: .main) {
      if let firstError {
        result(FlutterError(
          code: "schedule_failed",
          message: firstError.localizedDescription,
          details: nil
        ))
      } else {
        result(["scheduled": requests.count])
      }
    }
  }

  private func cancelAll(result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: pendingIdentifiers())
    result(["scheduled": 0])
  }

  private func pendingIdentifiers() -> [String] {
    var identifiers = [String]()
    for key in ["water", "move", "backfill"] {
      for index in 0..<12 {
        identifiers.append("\(Self.prefix)\(key).\(index)")
      }
    }
    return identifiers
  }

  private func dailyRequests(
    key: String,
    times: [(Int, Int)],
    title: String,
    body: String
  ) -> [UNNotificationRequest] {
    times.enumerated().map { index, item in
      var components = DateComponents()
      components.hour = item.0
      components.minute = item.1
      let trigger = UNCalendarNotificationTrigger(
        dateMatching: components,
        repeats: true
      )
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      content.sound = .default
      content.userInfo = ["route": "lifeos://today"]
      return UNNotificationRequest(
        identifier: "\(Self.prefix)\(key).\(index)",
        content: content,
        trigger: trigger
      )
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler:
      @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let route = response.notification.request.content.userInfo["route"] as? String
    if let route, let url = URL(string: route) {
      LifeOSIntentBridge.shared.handle(url: url)
    }
    completionHandler()
  }
}
