import ActivityKit
import Foundation

struct LifeOSWidgetSnapshot: Codable, Sendable {
  let steps: Double
  let remainingKcal: Double
  let targetKcal: Double
  let intakeKcal: Double
  let burnedKcal: Double
  let updatedAt: Date
}

@available(iOS 16.1, *)
struct LifeOSEnergyAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    let remainingKcal: Double
    let targetKcal: Double
    let intakeKcal: Double
    let burnedKcal: Double
  }

  let startedAt: Date
}
