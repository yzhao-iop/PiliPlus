import Flutter
import UIKit

/// 原生 Liquid Glass 平台视图 (iOS 26+).
final class GlassEffectPlugin: NSObject, FlutterPlugin {
  static let viewType = "piliplus/glass_effect"

  static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(
      GlassEffectViewFactory(messenger: registrar.messenger()),
      withId: viewType
    )
  }
}

final class GlassEffectViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> (FlutterMessageCodec & NSObjectProtocol)? {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    GlassEffectPlatformView(frame: frame, arguments: args)
  }
}

final class GlassEffectPlatformView: NSObject, FlutterPlatformView {
  private let container = UIView()

  init(frame: CGRect, arguments: Any?) {
    super.init()
    container.frame = frame
    container.backgroundColor = .clear
    container.isUserInteractionEnabled = false
    guard #available(iOS 26.0, *) else { return }
    let params = arguments as? [String: Any]
    let cornerRadius = (params?["cornerRadius"] as? NSNumber)?.doubleValue ?? 0
    let effect = UIGlassEffect()
    effect.isInteractive = false
    let glass = UIVisualEffectView(effect: effect)
    glass.frame = container.bounds
    glass.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    glass.isUserInteractionEnabled = false
    container.addSubview(glass)
    if cornerRadius > 0 {
      container.layer.cornerRadius = cornerRadius
      container.layer.cornerCurve = .continuous
      container.clipsToBounds = true
    }
  }

  func view() -> UIView {
    container
  }
}
