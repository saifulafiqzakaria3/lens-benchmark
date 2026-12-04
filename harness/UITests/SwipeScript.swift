import XCTest

/// The fixed scroll input sent to every app: the same number of identical swipes,
/// the same points, speed and pause. Distance travelled is an output (`last_row`), not an input.
///
/// Call `resolve(in:)` before the measured block. `run()` then only replays gestures
/// on pre-built coordinates and sleeps; it performs no element queries.
struct SwipeScript {
    static let defaultSwipes = 20
    /// Start and end of every swipe, as fractions of the app window.
    static let from = CGVector(dx: 0.5, dy: 0.8)
    static let to = CGVector(dx: 0.5, dy: 0.2)
    static let pressDuration: TimeInterval = 0.05
    static let velocity: XCUIGestureVelocity = .fast

    let swipes: Int
    /// Pause after each swipe.
    let pause: TimeInterval
    /// Wait after the last swipe so momentum stops and the app's 300 ms idle timer
    /// closes the `feed_scroll` interval inside the measured window.
    let settle: TimeInterval

    init(swipes: Int = SwipeScript.defaultSwipes, pause: TimeInterval = 0.4, settle: TimeInterval = 2.5) {
        self.swipes = swipes
        self.pause = pause
        self.settle = settle
    }

    struct Resolved {
        let start: XCUICoordinate
        let end: XCUICoordinate
        let script: SwipeScript
    }

    /// Resolve absolute coordinates once, outside any measured block. The window frame is
    /// read here (one query); the coordinates are then fixed offsets from the screen origin.
    @MainActor
    func resolve(in app: XCUIApplication) -> Resolved {
        let frame = app.windows.firstMatch.exists ? app.windows.firstMatch.frame : app.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        func point(_ v: CGVector) -> XCUICoordinate {
            origin.withOffset(CGVector(dx: frame.minX + frame.width * v.dx, dy: frame.minY + frame.height * v.dy))
        }
        return Resolved(start: point(Self.from), end: point(Self.to), script: self)
    }
}

extension SwipeScript.Resolved {
    /// Replays the swipes. Safe inside a measured block: no element lookups.
    @MainActor
    func run() {
        for _ in 0..<script.swipes {
            start.press(forDuration: SwipeScript.pressDuration, thenDragTo: end,
                        withVelocity: SwipeScript.velocity, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: script.pause)
        }
        Thread.sleep(forTimeInterval: script.settle)
    }
}
