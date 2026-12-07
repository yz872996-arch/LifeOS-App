import Flutter
import HealthKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let healthStore = HKHealthStore()
  private let notificationScheduler = LifeOSNotificationScheduler()

  // 授权弹窗只弹一次，用户在系统设置里改权限后我们无法感知，
  // 所以「是否已请求」与「是否真的读到过数据」必须分开记录。
  private let requestedKey = "lifeos.phone_health.requested"
  private let dataSeenKey = "lifeos.phone_health.data_seen"
  private let daysKey = "lifeos.phone_health.days"
  private let lastDayKey = "lifeos.phone_health.last_day"
  private let lastSyncAtKey = "lifeos.phone_health.last_sync_at"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerDeviceProbe(engineBridge)
    registerPhoneHealth(engineBridge)
    registerSystemIntegrations(engineBridge)
  }

  // MARK: - Device probe

  private func registerDeviceProbe(_ engineBridge: FlutterImplicitEngineBridge) {
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceProbe") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "lifeos/device_probe",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "probe" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result([
        "platform": "ios",
        "manufacturer": "Apple",
        "model": UIDevice.current.model,
        "os_version": "iOS \(UIDevice.current.systemVersion)",
        "health_kit": HKHealthStore.isHealthDataAvailable(),
        "native": true,
      ])
    }
  }

  // MARK: - Phone health

  private func registerPhoneHealth(_ engineBridge: FlutterImplicitEngineBridge) {
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PhoneHealth") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "lifeos/phone_health",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "HealthKit 不可用", details: nil))
        return
      }
      switch call.method {
      case "status":
        result(self.healthStatus())
      case "enable":
        self.requestHealthAccess(result: result)
      case "disable":
        // 只是停止同步；系统层面撤销权限需要用户自己去「健康」App。
        UserDefaults.standard.set(false, forKey: self.requestedKey)
        result(self.healthStatus())
      case "read":
        let args = call.arguments as? [String: Any]
        let days = min(max((args?["days"] as? Int) ?? 31, 1), 31)
        let rawCursor = (args?["cursor"] as? String)?.trimmingCharacters(
          in: .whitespacesAndNewlines
        ) ?? ""
        let cursorKey = rawCursor.isEmpty
          ? self.lastSyncAtKey
          : "\(self.lastSyncAtKey).\(rawCursor)"
        self.readHealth(days: days, cursorKey: cursorKey, result: result)
      case "openSettings":
        self.openHealthSettings(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - System integrations

  private func registerSystemIntegrations(_ engineBridge: FlutterImplicitEngineBridge) {
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LifeOSIntentBridge") {
      LifeOSIntentBridge.shared.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LifeOSNotifications") {
      notificationScheduler.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LifeOSWidgetIntegration") {
      LifeOSSystemIntegration.shared.register(with: registrar)
    }
  }

  private func healthTypes() -> Set<HKObjectType> {
    var types = Set<HKObjectType>()
    var quantityIdentifiers: [HKQuantityTypeIdentifier] = [
      .stepCount,
      .distanceWalkingRunning,
      .activeEnergyBurned,
      .heartRate,
      .restingHeartRate,
    ]
    // appleExerciseTime 是 iOS 16 才有的符号，部署目标是 15.0，
    // 直接用会编译不过。
    if #available(iOS 16.0, *) {
      quantityIdentifiers.append(.appleExerciseTime)
    }
    for identifier in quantityIdentifiers {
      if let type = HKObjectType.quantityType(forIdentifier: identifier) {
        types.insert(type)
      }
    }
    if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
      types.insert(sleep)
    }
    return types
  }

  private func healthStatus() -> [String: Any?] {
    let available = HKHealthStore.isHealthDataAvailable()
    let defaults = UserDefaults.standard
    let requested = defaults.bool(forKey: requestedKey)
    let dataSeen = defaults.bool(forKey: dataSeenKey)

    // HealthKit 出于隐私「永远不会」告诉我们读权限是否真的授予了。
    // 所以判断顺序是：系统不可用 > 没请求过 > 请求过但一条数据都没有 > 正常。
    var errorText: String?
    if !available {
      errorText = "这台设备不支持 HealthKit"
    } else if requested && !dataSeen {
      errorText = "还没有读到健康数据，请到「健康」App 检查 LifeOS 的数据访问权限"
    }

    return [
      "platform": "ios",
      "supported": available,
      "available": available,
      "enabled": available && requested,
      "permission_granted": requested && dataSeen,
      "notification_granted": true,
      "sensor_available": available,
      "days_recorded": defaults.integer(forKey: daysKey),
      "last_day": defaults.string(forKey: lastDayKey),
      "error": errorText,
    ]
  }

  private func requestHealthAccess(result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable() else {
      result(FlutterError(
        code: "unavailable",
        message: "这台设备不支持 HealthKit",
        details: nil
      ))
      return
    }
    healthStore.requestAuthorization(toShare: [], read: healthTypes()) { success, error in
      DispatchQueue.main.async {
        if let error {
          // 把 domain/code 一起带出去：缺 entitlement 时系统只说
          // "Missing com.apple.developer.healthkit entitlement"，
          // 但没有错误码就很难和「用户拒绝」区分开。
          let ns = error as NSError
          result(FlutterError(
            code: "permission_failed",
            message: "\(ns.localizedDescription) [\(ns.domain) \(ns.code)]",
            details: nil
          ))
          return
        }
        if success {
          UserDefaults.standard.set(true, forKey: self.requestedKey)
        }
        result(self.healthStatus())
      }
    }
  }

  private func openHealthSettings(result: @escaping FlutterResult) {
    // App 自己的设置页里没有健康权限开关，必须跳到「健康」App。
    if let url = URL(string: "x-apple-health://") {
      UIApplication.shared.open(url, options: [:]) { opened in
        if !opened, let fallback = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(fallback, options: [:], completionHandler: nil)
        }
        result(nil)
      }
      return
    }
    result(nil)
  }

  // MARK: - Reading

  private func readHealth(
    days: Int,
    cursorKey: String,
    result: @escaping FlutterResult
  ) {
    guard HKHealthStore.isHealthDataAvailable() else {
      result(FlutterError(
        code: "unavailable",
        message: "这台设备不支持 HealthKit",
        details: nil
      ))
      return
    }

    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    guard let requestedStart = calendar.date(byAdding: .day, value: -(days - 1), to: today),
          let end = calendar.date(byAdding: .day, value: 1, to: today) else {
      result([])
      return
    }

    let defaults = UserDefaults.standard
    let previousSync = defaults.object(forKey: cursorKey) as? Date
    var start = requestedStart
    if let previousSync, previousSync <= Date() {
      // 累计指标必须从一个完整的自然日算起；回看一天既能补齐昨晚睡眠，
      // 也能接住 HealthKit 延迟写入的跨午夜样本。
      let overlap = calendar.startOfDay(
        for: previousSync.addingTimeInterval(-86_400)
      )
      start = max(requestedStart, overlap)
    }
    let isBackfill = previousSync == nil

    let predicate = HKQuery.predicateForSamples(
      withStart: start,
      end: Date(),
      options: .strictStartDate
    )

    let group = DispatchGroup()
    let lock = NSLock()
    var values: [String: [String: Double]] = [:]
    var hadReadFailure = false
    var latestHeartRate: (value: Double, at: Date, source: String)?

    func dayKey(_ date: Date) -> String {
      let parts = calendar.dateComponents([.year, .month, .day], from: date)
      return String(
        format: "%04d-%02d-%02d",
        parts.year ?? 0,
        parts.month ?? 0,
        parts.day ?? 0
      )
    }

    func addValue(_ key: String, date: Date, value: Double) {
      guard value.isFinite, value >= 0 else { return }
      let day = dayKey(date)
      lock.lock()
      var item = values[day] ?? [:]
      item[key, default: 0] += value
      values[day] = item
      lock.unlock()
    }

    func markFailure() {
      lock.lock()
      hadReadFailure = true
      lock.unlock()
    }

    /// HealthKit 会把 iPhone、Watch 和第三方 App 的样本放在一起。
    /// 先按来源拆开再按天聚合：累计值取单一主来源，避免同一段路算两遍；
    /// 心率则对各来源平均值再做等权平均，避免设备多的来源放大权重。
    func queryQuantity(
      _ identifier: HKQuantityTypeIdentifier,
      key: String,
      unit: HKUnit,
      option: HKStatisticsOptions,
      multiplier: Double = 1
    ) {
      guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return }
      group.enter()
      let query = HKStatisticsCollectionQuery(
        quantityType: type,
        quantitySamplePredicate: predicate,
        options: [option, .separateBySource],
        anchorDate: start,
        intervalComponents: DateComponents(day: 1)
      )
      query.initialResultsHandler = { _, collection, error in
        if error != nil {
          markFailure()
        }
        collection?.enumerateStatistics(from: start, to: end) { statistics, _ in
          var quantity: Double?
          if option.contains(.cumulativeSum) {
            let sourceValues = (statistics.sources ?? []).compactMap {
              statistics.sumQuantity(for: $0)?.doubleValue(for: unit)
            }
            quantity = sourceValues.max()
              ?? statistics.sumQuantity()?.doubleValue(for: unit)
          } else if option.contains(.discreteAverage) {
            let sourceValues = (statistics.sources ?? []).compactMap {
              statistics.averageQuantity(for: $0)?.doubleValue(for: unit)
            }
            quantity = sourceValues.isEmpty
              ? statistics.averageQuantity()?.doubleValue(for: unit)
              : sourceValues.reduce(0, +) / Double(sourceValues.count)
          }
          if let quantity, quantity.isFinite {
            addValue(
              key,
              date: statistics.startDate,
              value: quantity * multiplier
            )
          }
        }
        group.leave()
      }
      healthStore.execute(query)
    }

    queryQuantity(.stepCount, key: "steps", unit: .count(), option: .cumulativeSum)
    queryQuantity(
      .distanceWalkingRunning,
      key: "distance_km",
      unit: .meterUnit(with: .kilo),
      option: .cumulativeSum
    )
    queryQuantity(.activeEnergyBurned, key: "active_kcal", unit: .kilocalorie(), option: .cumulativeSum)
    queryQuantity(
      .heartRate,
      key: "avg_hr",
      unit: HKUnit.count().unitDivided(by: .minute()),
      option: .discreteAverage
    )
    queryQuantity(
      .restingHeartRate,
      key: "resting_hr",
      unit: HKUnit.count().unitDivided(by: .minute()),
      option: .discreteAverage
    )
    if #available(iOS 16.0, *) {
      queryQuantity(.appleExerciseTime, key: "exercise_min", unit: .minute(), option: .cumulativeSum)
    }

    if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
      group.enter()
      // 多算一天，覆盖「昨晚」这一段。
      let sleepStart = calendar.date(byAdding: .day, value: -1, to: start) ?? start
      let sleepPredicate = HKQuery.predicateForSamples(
        withStart: sleepStart,
        end: end,
        options: []
      )
      let query = HKSampleQuery(
        sampleType: sleepType,
        predicate: sleepPredicate,
        limit: HKObjectQueryNoLimit,
        sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
      ) { _, samples, error in
        if error != nil {
          markFailure()
        }
        let categories = (samples as? [HKCategorySample]) ?? []
        let asleep = categories.filter { sample in
          let value = sample.value
          if #available(iOS 16.0, *) {
            return value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
              || value == HKCategoryValueSleepAnalysis.asleepCore.rawValue
              || value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
              || value == HKCategoryValueSleepAnalysis.asleepREM.rawValue
          }
          return value == HKCategoryValueSleepAnalysis.asleep.rawValue
        }

        // 按来源分组：iPhone 自动估算、Apple Watch、AutoSleep 等会写重复的样本，
        // 跨来源合并会把一晚算成十几个小时。只取「覆盖时长最长」的那个来源。
        var bySource: [String: [HKCategorySample]] = [:]
        for sample in asleep {
          let source = sample.sourceRevision.source.bundleIdentifier
          bySource[source, default: []].append(sample)
        }
        func coveredSeconds(_ list: [HKCategorySample]) -> Double {
          list.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) }
        }
        let chosen = bySource.max { coveredSeconds($0.value) < coveredSeconds($1.value) }?.value ?? []

        var merged: [(Date, Date)] = []
        for sample in chosen {
          if let last = merged.last, sample.startDate <= last.1 {
            merged[merged.count - 1].1 = max(last.1, sample.endDate)
          } else {
            merged.append((sample.startDate, sample.endDate))
          }
        }
        for interval in merged {
          let hours = interval.1.timeIntervalSince(interval.0) / 3_600
          // 单日睡眠不可能超过 24 小时，超出说明数据异常。
          guard hours > 0, hours <= 24 else { continue }
          addValue("sleep_hours", date: interval.1, value: hours)
        }
        group.leave()
      }
      healthStore.execute(query)
    }

    if let heartRateType = HKObjectType.quantityType(forIdentifier: .heartRate) {
      group.enter()
      let latestQuery = HKSampleQuery(
        sampleType: heartRateType,
        predicate: predicate,
        limit: 1,
        sortDescriptors: [
          NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false),
        ]
      ) { _, samples, error in
        if error != nil {
          markFailure()
        }
        if let sample = (samples as? [HKQuantitySample])?.first {
          let unit = HKUnit.count().unitDivided(by: .minute())
          let value = sample.quantity.doubleValue(for: unit)
          if value.isFinite, value > 0 {
            let revision = sample.sourceRevision
            let identity = [
              revision.source.name,
              revision.source.bundleIdentifier,
              revision.productType ?? "",
            ].joined(separator: " ").lowercased()
            let source: String
            if identity.contains("watch") {
              source = "Apple Watch"
            } else if identity.contains("iphone") || identity.contains("phone") {
              source = "iPhone"
            } else {
              source = revision.source.name.isEmpty
                ? "HealthKit"
                : revision.source.name
            }
            lock.lock()
            latestHeartRate = (value, sample.endDate, source)
            lock.unlock()
          }
        }
        group.leave()
      }
      healthStore.execute(latestQuery)
    }

    group.notify(queue: .main) {
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      lock.lock()
      let latest = latestHeartRate
      let readFailed = hadReadFailure
      lock.unlock()
      let summaries = values.compactMap { day, item -> [String: Any]? in
        guard item.values.contains(where: { $0 > 0 }) else { return nil }
        var summary: [String: Any] = [
          "date": day,
          "steps": Int((item["steps"] ?? 0).rounded()),
          "distance_km": item["distance_km"] ?? 0,
          "active_kcal": item["active_kcal"] ?? 0,
          "exercise_min": Int((item["exercise_min"] ?? 0).rounded()),
          "source": "healthkit_phone",
        ]
        if let sleep = item["sleep_hours"], sleep > 0 {
          summary["sleep_hours"] = sleep
        }
        if let avg = item["avg_hr"], avg > 0 {
          summary["avg_hr"] = avg
        }
        if let resting = item["resting_hr"], resting > 0 {
          summary["resting_hr"] = resting
        }
        if let latest,
           day == dayKey(latest.at) {
          summary["latest_hr"] = latest.value
          summary["latest_hr_at"] = formatter.string(from: latest.at)
          summary["latest_hr_source"] = latest.source
        }
        return summary
      }.sorted {
        ($0["date"] as? String ?? "") > ($1["date"] as? String ?? "")
      }

      if isBackfill {
        defaults.set(summaries.count, forKey: self.daysKey)
      } else {
        defaults.set(
          max(defaults.integer(forKey: self.daysKey), summaries.count),
          forKey: self.daysKey
        )
      }
      defaults.set(summaries.first?["date"] as? String, forKey: self.lastDayKey)
      if !summaries.isEmpty {
        defaults.set(true, forKey: self.dataSeenKey)
        if !readFailed {
          // 只有完整读完才推进游标；失败或还没读到数据时下次仍会回补。
          defaults.set(Date(), forKey: cursorKey)
        }
      }
      result(summaries)
    }
  }
}
