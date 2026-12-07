import AppIntents
import SwiftUI
import WidgetKit

@main
struct LifeOSWidgetBundle: WidgetBundle {
  @WidgetBundleBuilder
  var body: some Widget {
    LifeOSOverviewWidget()
    if #available(iOS 16.1, *) {
      LifeOSLiveActivityWidget()
    }
    if #available(iOS 18.0, *) {
      LifeOSWaterControl()
    }
  }
}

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

  static func readSnapshot() -> LifeOSWidgetSnapshot? {
    guard let defaults = sharedDefaults,
          let data = defaults.data(forKey: snapshotKey) else {
      return nil
    }
    return try? JSONDecoder().decode(LifeOSWidgetSnapshot.self, from: data)
  }
}

struct LifeOSWidgetEntry: TimelineEntry {
  let date: Date
  let snapshot: LifeOSWidgetSnapshot?
}

struct LifeOSWidgetProvider: TimelineProvider {
  func placeholder(in context: Context) -> LifeOSWidgetEntry {
    LifeOSWidgetEntry(date: Date(), snapshot: nil)
  }

  func getSnapshot(
    in context: Context,
    completion: @escaping (LifeOSWidgetEntry) -> Void
  ) {
    completion(LifeOSWidgetEntry(date: Date(), snapshot: LifeOSWidgetShared.readSnapshot()))
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<LifeOSWidgetEntry>) -> Void
  ) {
    let now = Date()
    let entry = LifeOSWidgetEntry(date: now, snapshot: LifeOSWidgetShared.readSnapshot())
    completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(15 * 60))))
  }
}

struct LifeOSOverviewWidget: Widget {
  let kind = "LifeOSOverviewWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: LifeOSWidgetProvider()) { entry in
      LifeOSWidgetRoot(entry: entry)
    }
    .configurationDisplayName("Today")
    .description("今日能量与步数。")
    .supportedFamilies([.systemSmall, .accessoryRectangular])
  }
}

private struct LifeOSWidgetRoot: View {
  let entry: LifeOSWidgetEntry

  var body: some View {
    if #available(iOS 17.0, *) {
      LifeOSWidgetView(entry: entry)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "lifeos://today"))
    } else {
      LifeOSWidgetView(entry: entry)
        .widgetURL(URL(string: "lifeos://today"))
    }
  }
}

struct LifeOSWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: LifeOSWidgetEntry

  private var progress: Double {
    guard let snapshot = entry.snapshot, snapshot.targetKcal > 0 else {
      return 0
    }
    return min(max(snapshot.remainingKcal / snapshot.targetKcal, 0), 1)
  }

  var body: some View {
    if family == .accessoryRectangular {
      HStack(spacing: 8) {
        Image(systemName: "figure.walk")
        Text(entry.snapshot.map { "\(Int($0.steps.rounded())) 步" } ?? "打开 LifeOS 查看步数")
          .font(.headline)
      }
    } else {
      VStack(alignment: .leading, spacing: 7) {
        HStack {
          Text("Today")
            .font(.headline)
          Spacer()
          Image(systemName: "flame.fill")
            .foregroundStyle(.orange)
        }
        ZStack {
          Circle()
            .stroke(.quaternary, lineWidth: 8)
          Circle()
            .trim(from: 0, to: progress)
            .stroke(
              AngularGradient(
                colors: [.mint, .orange, .pink],
                center: .center
              ),
              style: StrokeStyle(lineWidth: 8, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
          VStack(spacing: 1) {
            Text(entry.snapshot.map { "\(Int($0.remainingKcal.rounded()))" } ?? "—")
              .font(.title3.weight(.bold))
            Text(entry.snapshot == nil ? "打开 App" : "千卡余量")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
        }
        if let snapshot = entry.snapshot {
          Text("\(Int(snapshot.steps.rounded())) 步")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
        }
      }
    }
  }
}

@available(iOS 16.1, *)
struct LifeOSLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LifeOSEnergyAttributes.self) { context in
      HStack(spacing: 12) {
        Image(systemName: "flame.fill")
          .foregroundStyle(.orange)
        VStack(alignment: .leading, spacing: 2) {
          Text("今日能量")
            .font(.caption)
            .foregroundStyle(.secondary)
          Text("还有 \(Int(context.state.remainingKcal.rounded())) 千卡")
            .font(.headline)
        }
        Spacer()
        Text("\(Int(context.state.intakeKcal.rounded())) / \(Int(context.state.targetKcal.rounded()))")
          .font(.caption.weight(.semibold))
      }
      .padding()
      .activityBackgroundTint(.black.opacity(0.72))
      .widgetURL(URL(string: "lifeos://today"))
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Label("今日", systemImage: "flame.fill")
            .foregroundStyle(.orange)
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text("\(Int(context.state.remainingKcal.rounded())) 千卡")
            .font(.headline)
        }
        DynamicIslandExpandedRegion(.bottom) {
          ProgressView(
            value: max(0, min(context.state.intakeKcal, context.state.targetKcal)),
            total: max(context.state.targetKcal, 1)
          )
          .tint(.orange)
        }
      } compactLeading: {
        Image(systemName: "flame.fill")
          .foregroundStyle(.orange)
      } compactTrailing: {
        Text("\(Int(context.state.remainingKcal.rounded()))")
          .font(.caption2.weight(.bold))
      } minimal: {
        Image(systemName: "flame.fill")
          .foregroundStyle(.orange)
      }
      .widgetURL(URL(string: "lifeos://today"))
    }
  }
}

@available(iOS 18.0, *)
struct LifeOSWaterControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "LifeOSWaterControl") {
      ControlWidgetButton(
        action: OpenURLIntent(
          URL(string: "lifeos://intent/record-water?ml=250")!
        )
      ) {
        Label("记录喝水", systemImage: "drop.fill")
      }
    }
    .displayName("记录喝水")
    .description("打开 LifeOS 并记录 250 毫升饮水。")
  }
}
