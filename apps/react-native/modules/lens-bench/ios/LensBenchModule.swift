import ExpoModulesCore
import Foundation
import os

// Lens bench shim. The only native code in the React Native app (spec/app-release1.md, "Bench shim").
public class LensBenchModule: Module {
  private static let signposter = OSSignposter(subsystem: "dev.lens.bench", category: "scenario")
  private static var open: [String: OSSignpostIntervalState] = [:]
  private static let lock = NSLock()

  public func definition() -> ModuleDefinition {
    Name("LensBench")

    Function("event") { (name: String) in
      Self.emit(name)
    }

    Function("beginInterval") { (name: String, animation: Bool) in
      Self.begin(name, animation: animation)
    }

    Function("endInterval") { (name: String) in
      Self.end(name)
    }

    Function("thermalState") { () -> Int in
      ProcessInfo.processInfo.thermalState.rawValue
    }

    Function("memoryFootprintMB") { () -> Int in
      Self.footprintMB()
    }

    Function("launchString") { (name: String) -> String? in
      UserDefaults.standard.string(forKey: name)
    }

    Function("launchFlag") { (name: String) -> Bool in
      UserDefaults.standard.bool(forKey: name)
    }

    Function("stallMainThread") { (ms: Int) in
      // Busy-wait on the main (UI) thread, not the JS thread.
      DispatchQueue.main.async {
        let until = Date().addingTimeInterval(Double(ms) / 1000)
        while Date() < until {}
      }
    }
  }

  // OSSignposter needs StaticString names, so each spec name is mapped explicitly.
  private static func emit(_ name: String) {
    switch name {
    case "feed_ready": signposter.emitEvent("feed_ready")
    default: break
    }
  }

  private static func begin(_ name: String, animation: Bool) {
    let id = signposter.makeSignpostID()
    let state: OSSignpostIntervalState
    switch (name, animation) {
    case ("feed_scroll", true): state = signposter.beginAnimationInterval("feed_scroll", id: id)
    case ("hero", true): state = signposter.beginAnimationInterval("hero", id: id)
    case ("lab_chart", true): state = signposter.beginAnimationInterval("lab_chart", id: id)
    case ("feed_scroll", false): state = signposter.beginInterval("feed_scroll", id: id)
    case ("hero", false): state = signposter.beginInterval("hero", id: id)
    case ("lab_chart", false): state = signposter.beginInterval("lab_chart", id: id)
    case ("lab_filter", _): state = signposter.beginInterval("lab_filter", id: id)
    case ("lab_sort_ui", _): state = signposter.beginInterval("lab_sort_ui", id: id)
    case ("lab_sort_bg", _): state = signposter.beginInterval("lab_sort_bg", id: id)
    default: return
    }
    lock.lock(); open[name] = state; lock.unlock()
  }

  private static func end(_ name: String) {
    lock.lock(); let state = open.removeValue(forKey: name); lock.unlock()
    guard let state else { return }
    switch name {
    case "feed_scroll": signposter.endInterval("feed_scroll", state)
    case "hero": signposter.endInterval("hero", state)
    case "lab_chart": signposter.endInterval("lab_chart", state)
    case "lab_filter": signposter.endInterval("lab_filter", state)
    case "lab_sort_ui": signposter.endInterval("lab_sort_ui", state)
    case "lab_sort_bg": signposter.endInterval("lab_sort_bg", state)
    default: break
    }
  }

  private static func footprintMB() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    guard kr == KERN_SUCCESS else { return 0 }
    return Int(info.phys_footprint / 1_048_576)
  }
}
