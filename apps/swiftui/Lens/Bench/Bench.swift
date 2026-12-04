import Foundation
import os
import Synchronization
import QuartzCore

/// The bench shim: the same operations React Native and Flutter get from their
/// native module, implemented as a plain Swift type.
enum Bench {
    static let signposter = OSSignposter(subsystem: "dev.lens.bench", category: "scenario")

    private static let open = Mutex<[String: OSSignpostIntervalState]>([:])

    static func event(_ name: StaticString) {
        signposter.emitEvent(name)
    }

    /// Begins an interval unless one with the same name is already open.
    static func beginInterval(_ name: StaticString, animation: Bool) {
        let key = name.description
        open.withLock { intervals in
            guard intervals[key] == nil else { return }
            let state = animation
                ? signposter.beginAnimationInterval(name, id: .exclusive)
                : signposter.beginInterval(name, id: .exclusive)
            intervals[key] = state
        }
    }

    static func endInterval(_ name: StaticString) {
        let key = name.description
        let state = open.withLock { $0.removeValue(forKey: key) }
        if let state { signposter.endInterval(name, state) }
    }

    static func isOpen(_ name: StaticString) -> Bool {
        let key = name.description
        return open.withLock { $0[key] != nil }
    }

    static func thermalState() -> Int {
        ProcessInfo.processInfo.thermalState.rawValue
    }

    /// task_vm_info.phys_footprint / 1_048_576
    static func memoryFootprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Int(info.phys_footprint / 1_048_576)
    }

    static func launchString(_ name: String) -> String? {
        UserDefaults.standard.string(forKey: name)
    }

    static func launchFlag(_ name: String) -> Bool {
        UserDefaults.standard.bool(forKey: name)
    }

    /// Busy-waits on the calling (main) thread.
    static func stallMainThread(ms: Int) {
        let end = CACurrentMediaTime() + Double(ms) / 1000
        while CACurrentMediaTime() < end {}
    }
}

/// Launch arguments, read once.
enum LaunchConfig {
    static let baseURL: URL = {
        if let value = Bench.launchString("baseURL"), let url = URL(string: value) { return url }
        return URL(string: "http://localhost:8080")!
    }()
    static let bench = Bench.launchFlag("bench")
    static let stall = Bench.launchFlag("stall")
    static let overlay = Bench.launchFlag("overlay")

    static var mode: String {
        #if DEBUG
        "debug"
        #else
        "release"
        #endif
    }
}

/// Calls `body` on the main thread at the next display refresh, which is the
/// first frame that contains whatever the current run-loop pass committed.
@MainActor
final class NextFrame: NSObject {
    private var link: CADisplayLink?
    private var body: (@MainActor () -> Void)?
    private static var pending: Set<NextFrame> = []

    static func run(_ body: @escaping @MainActor () -> Void) {
        let waiter = NextFrame()
        waiter.body = body
        pending.insert(waiter)
        let link = CADisplayLink(target: waiter, selector: #selector(tick))
        waiter.link = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func tick() {
        link?.invalidate()
        link = nil
        let body = self.body
        self.body = nil
        NextFrame.pending.remove(self)
        body?()
    }
}
