import Flutter
import UIKit

/// iOS 26 原生 Liquid Glass 的平台视图。
///
/// Dart 侧只把它当作透明背景层，文字和交互仍由 Flutter 绘制，这样平台视图
/// 不会截获手势，也能在旧系统上无缝退回 liquid_glass_easy。
final class LifeOSNativeGlassFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> any FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> any FlutterPlatformView {
    LifeOSNativeGlassView(
      frame: frame,
      arguments: args as? [String: Any] ?? [:]
    )
  }
}

private final class LifeOSNativeGlassView: NSObject, FlutterPlatformView {
  private let container = UIView()
  private let effectView: UIVisualEffectView

  init(frame: CGRect, arguments: [String: Any]) {
    let radius = (arguments["cornerRadius"] as? NSNumber)?.doubleValue ?? 22
    if #available(iOS 26.0, *) {
      let style = (arguments["style"] as? String) == "clear"
        ? UIGlassEffect.Style.clear
        : UIGlassEffect.Style.regular
      let effect = UIGlassEffect(style: style)
      effect.isInteractive = (arguments["interactive"] as? Bool) ?? false
      if let tint = Self.color(from: arguments["tintArgb"] as? NSNumber) {
        effect.tintColor = tint
      }
      effectView = UIVisualEffectView(effect: effect)
    } else {
      effectView = UIVisualEffectView(
        effect: UIBlurEffect(style: .systemUltraThinMaterial)
      )
    }
    super.init()

    container.backgroundColor = .clear
    container.isUserInteractionEnabled = false
    container.layer.cornerRadius = radius
    container.layer.cornerCurve = .continuous
    container.layer.masksToBounds = true

    effectView.translatesAutoresizingMaskIntoConstraints = false
    effectView.isUserInteractionEnabled = false
    container.addSubview(effectView)
    NSLayoutConstraint.activate([
      effectView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      effectView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      effectView.topAnchor.constraint(equalTo: container.topAnchor),
      effectView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ])
  }

  func view() -> UIView {
    container
  }

  private static func color(from value: NSNumber?) -> UIColor? {
    guard let value else { return nil }
    let argb = UInt32(truncatingIfNeeded: value.uint64Value)
    let alpha = CGFloat((argb >> 24) & 0xFF) / 255
    let red = CGFloat((argb >> 16) & 0xFF) / 255
    let green = CGFloat((argb >> 8) & 0xFF) / 255
    let blue = CGFloat(argb & 0xFF) / 255
    return UIColor(red: red, green: green, blue: blue, alpha: alpha * 0.22)
  }
}
