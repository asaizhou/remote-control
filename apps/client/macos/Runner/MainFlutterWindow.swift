import Cocoa
import CoreGraphics
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    InputSimulator.register(with: flutterViewController.registrar(forPlugin: "InputSimulator"))

    super.awakeFromNib()
  }
}

final class InputSimulator: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "remote_control/input",
      binaryMessenger: registrar.messenger
    )
    registrar.addMethodCallDelegate(InputSimulator(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getScreenSize":
      guard let screen = NSScreen.main else {
        result(FlutterError(code: "no_screen", message: "No main screen", details: nil))
        return
      }
      result([
        "width": Double(screen.frame.width),
        "height": Double(screen.frame.height),
      ])

    case "mouseMove":
      guard let point = point(from: call.arguments) else {
        result(badArguments())
        return
      }
      CGEvent(
        mouseEventSource: nil,
        mouseType: .mouseMoved,
        mouseCursorPosition: point,
        mouseButton: .left
      )?.post(tap: .cghidEventTap)
      result(nil)

    case "mouseDown":
      guard let args = call.arguments as? [String: Any],
            let point = point(from: args) else {
        result(badArguments())
        return
      }
      let button = mouseButton(args["button"] as? String)
      CGEvent(
        mouseEventSource: nil,
        mouseType: mouseDownType(button),
        mouseCursorPosition: point,
        mouseButton: button
      )?.post(tap: .cghidEventTap)
      result(nil)

    case "mouseUp":
      guard let args = call.arguments as? [String: Any],
            let point = point(from: args) else {
        result(badArguments())
        return
      }
      let button = mouseButton(args["button"] as? String)
      CGEvent(
        mouseEventSource: nil,
        mouseType: mouseUpType(button),
        mouseCursorPosition: point,
        mouseButton: button
      )?.post(tap: .cghidEventTap)
      result(nil)

    case "mouseScroll":
      guard let args = call.arguments as? [String: Any] else {
        result(badArguments())
        return
      }
      let dx = intValue(args["dx"])
      let dy = intValue(args["dy"])
      CGEvent(
        scrollWheelEvent2Source: nil,
        units: .line,
        wheelCount: 2,
        wheel1: Int32(dy),
        wheel2: Int32(dx),
        wheel3: 0
      )?.post(tap: .cghidEventTap)
      result(nil)

    case "keyDown", "keyUp":
      guard let args = call.arguments as? [String: Any],
            let keyCode = args["keyCode"] as? Int else {
        result(badArguments())
        return
      }
      let event = CGEvent(
        keyboardEventSource: nil,
        virtualKey: CGKeyCode(keyCode),
        keyDown: call.method == "keyDown"
      )
      event?.flags = eventFlags(args["modifiers"] as? [String])
      event?.post(tap: .cghidEventTap)
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func point(from arguments: Any?) -> CGPoint? {
    guard let args = arguments as? [String: Any] else {
      return nil
    }
    return point(from: args)
  }

  private func point(from args: [String: Any]) -> CGPoint? {
    guard let screen = NSScreen.main else {
      return nil
    }
    let x = CGFloat(doubleValue(args["x"]))
    let y = CGFloat(doubleValue(args["y"]))
    return CGPoint(x: screen.frame.minX + x, y: screen.frame.maxY - y)
  }

  private func mouseButton(_ value: String?) -> CGMouseButton {
    switch value {
    case "right":
      return .right
    case "middle":
      return .center
    default:
      return .left
    }
  }

  private func mouseDownType(_ button: CGMouseButton) -> CGEventType {
    switch button {
    case .right:
      return .rightMouseDown
    case .center:
      return .otherMouseDown
    default:
      return .leftMouseDown
    }
  }

  private func mouseUpType(_ button: CGMouseButton) -> CGEventType {
    switch button {
    case .right:
      return .rightMouseUp
    case .center:
      return .otherMouseUp
    default:
      return .leftMouseUp
    }
  }

  private func eventFlags(_ modifiers: [String]?) -> CGEventFlags {
    var flags = CGEventFlags()
    for modifier in modifiers ?? [] {
      switch modifier {
      case "shift":
        flags.insert(.maskShift)
      case "control":
        flags.insert(.maskControl)
      case "option":
        flags.insert(.maskAlternate)
      case "command":
        flags.insert(.maskCommand)
      default:
        continue
      }
    }
    return flags
  }

  private func doubleValue(_ value: Any?) -> Double {
    if let number = value as? NSNumber {
      return number.doubleValue
    }
    if let value = value as? Double {
      return value
    }
    if let value = value as? Int {
      return Double(value)
    }
    return 0
  }

  private func intValue(_ value: Any?) -> Int {
    if let number = value as? NSNumber {
      return number.intValue
    }
    if let value = value as? Int {
      return value
    }
    if let value = value as? Double {
      return Int(value)
    }
    return 0
  }

  private func badArguments() -> FlutterError {
    FlutterError(code: "bad_args", message: "Invalid input arguments", details: nil)
  }
}
