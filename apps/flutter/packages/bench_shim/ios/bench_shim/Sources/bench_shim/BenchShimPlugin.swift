import Flutter
import UIKit
import os

/// Lens bench shim: signposts, thermal state, memory footprint and launch arguments.
/// The only native code in the Flutter app (spec/app-release1.md, "Bench shim").
public class BenchShimPlugin: NSObject, FlutterPlugin {
  private let signposter = OSSignposter(subsystem: "dev.lens.bench", category: "scenario")
  private var open: [String: OSSignpostIntervalState] = [:]

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "dev.lens/bench_shim", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(BenchShimPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    let name = args["name"] as? String ?? ""
    switch call.method {
    case "event":
      event(name: name); result(nil)
    case "beginInterval":
      beginInterval(name: name, animation: args["animation"] as? Bool ?? false); result(nil)
    case "endInterval":
      endInterval(name: name); result(nil)
    case "thermalState":
      result(thermalState())
    case "memoryFootprintMB":
      result(memoryFootprintMB())
    case "launchString":
      result(launchString(name: name))
    case "launchFlag":
      result(launchFlag(name: name))
    case "stallMainThread":
      stallMainThread(ms: args["ms"] as? Int ?? 0); result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // OSSignposter needs StaticString names, so map the fixed spec names.
  private func emit(_ name: String, _ body: (StaticString) -> Void) {
    switch name {
    case "feed_ready": body("feed_ready")
    case "feed_scroll": body("feed_scroll")
    case "hero": body("hero")
    case "lab_filter": body("lab_filter")
    case "lab_sort_ui": body("lab_sort_ui")
    case "lab_sort_bg": body("lab_sort_bg")
    case "lab_chart": body("lab_chart")
    default: break
    }
  }

  func event(name: String) {
    emit(name) { signposter.emitEvent($0) }
  }

  func beginInterval(name: String, animation: Bool) {
    emit(name) { n in
      let id = signposter.makeSignpostID()
      open[name] = animation
        ? signposter.beginAnimationInterval(n, id: id)
        : signposter.beginInterval(n, id: id)
    }
  }

  func endInterval(name: String) {
    guard let state = open.removeValue(forKey: name) else { return }
    emit(name) { signposter.endInterval($0, state) }
  }

  func thermalState() -> Int {
    ProcessInfo.processInfo.thermalState.rawValue
  }

  func memoryFootprintMB() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return kr == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
  }

  func launchString(name: String) -> String? {
    UserDefaults.standard.string(forKey: name)
  }

  func launchFlag(name: String) -> Bool {
    UserDefaults.standard.bool(forKey: name)
  }

  func stallMainThread(ms: Int) {
    let end = CFAbsoluteTimeGetCurrent() + Double(ms) / 1000
    while CFAbsoluteTimeGetCurrent() < end {}
  }
}
