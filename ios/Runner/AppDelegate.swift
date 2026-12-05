import Flutter
import SwiftUI
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var appIconChannel: FlutterMethodChannel?
  private let hingeBridge = HingeBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let railRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "DuoTabRail") {
      railRegistrar.register(
        DuoTabRailFactory(messenger: railRegistrar.messenger()),
        withId: "wallrio/duo_tab_rail"
      )
    }
    FlutterEventChannel(
      name: "wallrio/hinge",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setStreamHandler(hingeBridge)
    let channel = FlutterMethodChannel(
      name: "com.shadowteam.wallrio/app_icon",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "setIcon",
            let arguments = call.arguments as? [String: Any],
            let iconKey = arguments["iconKey"] as? String,
            iconKey == "icon_default" || iconKey == "icon_winter" ||
              iconKey == "icon_christmas" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard UIApplication.shared.supportsAlternateIcons else {
        result(FlutterError(
          code: "ALTERNATE_ICONS_UNAVAILABLE",
          message: "Alternate app icons are not available on this device.",
          details: nil
        ))
        return
      }

      let alternateName: String?
      switch iconKey {
      case "icon_winter": alternateName = "Winter"
      case "icon_christmas": alternateName = "Christmas"
      default: alternateName = nil
      }
      // iOS shows its own "You have changed the icon" pop-up on every call,
      // even when nothing changes, so only call it when the icon differs.
      if UIApplication.shared.alternateIconName == alternateName {
        result(nil)
        return
      }
      UIApplication.shared.setAlternateIconName(alternateName) { error in
        if let error {
          result(FlutterError(
            code: "ICON_UPDATE_FAILED",
            message: error.localizedDescription,
            details: nil
          ))
        } else {
          result(nil)
        }
      }
    }
    appIconChannel = channel
  }
}

// MARK: - iPhone Duo tab rail

/// Vertical Liquid Glass tab bar for the iPhone Duo's status-bar strip; UIKit's
/// tab bar has no vertical layout, so it is drawn in SwiftUI with glass APIs.
final class DuoTabRailFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    DuoTabRailPlatformView(viewId: viewId, args: args as? [String: Any] ?? [:], messenger: messenger)
  }
}

final class DuoTabRailModel: ObservableObject {
  @Published var index: Int
  @Published var tint: Color
  let symbols: [String]
  let labels: [String]
  var onSelect: (Int) -> Void = { _ in }

  init(index: Int, tint: Color, symbols: [String], labels: [String]) {
    self.index = index
    self.tint = tint
    self.symbols = symbols
    self.labels = labels
  }
}

final class DuoTabRailPlatformView: NSObject, FlutterPlatformView {
  private let host: UIHostingController<DuoTabRail>
  private let channel: FlutterMethodChannel
  private let model: DuoTabRailModel

  init(viewId: Int64, args: [String: Any], messenger: FlutterBinaryMessenger) {
    model = DuoTabRailModel(
      index: args["index"] as? Int ?? 0,
      tint: Color(argb: args["tint"] as? Int ?? 0xFF37C3A3),
      symbols: args["symbols"] as? [String] ?? [],
      labels: args["labels"] as? [String] ?? []
    )
    host = UIHostingController(rootView: DuoTabRail(model: model))
    host.view.backgroundColor = .clear
    host.overrideUserInterfaceStyle = (args["isDark"] as? Bool ?? true) ? .dark : .light
    channel = FlutterMethodChannel(name: "wallrio/duo_tab_rail_\(viewId)", binaryMessenger: messenger)
    super.init()
    model.onSelect = { [weak self] i in self?.channel.invokeMethod("select", arguments: i) }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self, let args = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      if let index = args["index"] as? Int { self.model.index = index }
      if let tint = args["tint"] as? Int { self.model.tint = Color(argb: tint) }
      if let isDark = args["isDark"] as? Bool {
        self.host.overrideUserInterfaceStyle = isDark ? .dark : .light
      }
      result(nil)
    }
  }

  func view() -> UIView { host.view }
}

struct DuoTabRail: View {
  @ObservedObject var model: DuoTabRailModel
  @Namespace private var glass

  var body: some View {
    Group {
      if #available(iOS 26.0, *) {
        GlassEffectContainer(spacing: 8) {
          items(selection: { i in
            Circle()
              .fill(.clear)
              .glassEffect(.regular.interactive(), in: .circle)
              .glassEffectID("selection", in: glass)
          })
          .padding(6)
          .glassEffect(.regular.interactive(), in: .capsule)
        }
      } else {
        items(selection: { _ in Circle().fill(Color.primary.opacity(0.12)) })
          .padding(6)
          .background(.ultraThinMaterial, in: Capsule())
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.spring(response: 0.38, dampingFraction: 0.78), value: model.index)
  }

  private func items<S: View>(selection: @escaping (Int) -> S) -> some View {
    VStack(spacing: 2) {
      ForEach(model.symbols.indices, id: \.self) { i in
        Button {
          UISelectionFeedbackGenerator().selectionChanged()
          model.index = i
          model.onSelect(i)
        } label: {
          Image(systemName: model.symbols[i])
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(i == model.index ? model.tint : Color.primary)
            .frame(width: 48, height: 48)
            .background { if i == model.index { selection(i) } }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.labels.indices.contains(i) ? model.labels[i] : "")
        .accessibilityAddTraits(i == model.index ? .isSelected : [])
      }
    }
  }
}

private extension Color {
  init(argb: Int) {
    self.init(
      .sRGB,
      red: Double((argb >> 16) & 0xFF) / 255,
      green: Double((argb >> 8) & 0xFF) / 255,
      blue: Double(argb & 0xFF) / 255,
      opacity: Double((argb >> 24) & 0xFF) / 255
    )
  }
}

// MARK: - Hinge

/// Streams the fold hinge (iOS 27.1+) to Flutter, which has no iOS display
/// features: {"status": "closed" | "partiallyOpen" | "fullyOpen" | "unknown", "angle": degrees}.
final class HingeBridge: NSObject, FlutterStreamHandler {
  private var sink: FlutterEventSink?
  private var interaction: AnyObject?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    attach()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func attach(retries: Int = 20) {
    guard interaction == nil else { return }
    guard #available(iOS 27.1, *) else { return }
    let window = UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow }
      .first
    guard let window else {
      // The window may not exist yet on a cold start.
      if retries > 0 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.attach(retries: retries - 1) }
      }
      return
    }
    let hinge = UIHingeInteraction { [weak self] _, update in
      self?.send(update.hinge)
    }
    window.addInteraction(hinge)
    interaction = hinge
  }

  @available(iOS 27.1, *)
  private func send(_ hinge: UIHinge?) {
    guard let sink else { return }
    let status: String
    switch hinge?.status {
    case .closed: status = "closed"
    case .partiallyOpen: status = "partiallyOpen"
    case .fullyOpen: status = "fullyOpen"
    default: status = "unknown"
    }
    sink(["status": status, "angle": Double(hinge?.angle ?? 0)])
  }
}
