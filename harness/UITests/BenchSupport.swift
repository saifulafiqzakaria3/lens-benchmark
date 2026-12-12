import XCTest

/// Parsed `bench_status` text: `mode=release;thermal=0;last=212;mem=143`.
struct BenchStatus: Equatable {
    var mode: String
    var thermal: Int
    var last: Int
    var mem: Int

    static func parse(_ text: String) -> BenchStatus? {
        var fields: [String: String] = [:]
        for part in text.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2 { fields[kv[0]] = kv[1] }
        }
        guard let mode = fields["mode"], let thermal = fields["thermal"].flatMap(Int.init) else { return nil }
        return BenchStatus(mode: mode,
                           thermal: thermal,
                           last: fields["last"].flatMap(Int.init) ?? -1,
                           mem: fields["mem"].flatMap(Int.init) ?? -1)
    }
}

/// Accessibility identifiers from spec/app-release1.md. The harness depends on these exact strings.
enum LensID {
    static let tabFeed = "tab_feed"
    static let tabLab = "tab_lab"
    static let feedList = "feed_list"
    static func feedCard(_ n: Int) -> String { "feed_card_\(n)" }
    static let detailScreen = "detail_screen"
    static let detailClose = "detail_close"
    static let labFilterRun = "lab_filter_run"
    static let labFilterResult = "lab_filter_result"
    static let labSortUIRun = "lab_sort_ui_run"
    static let labSortBGRun = "lab_sort_bg_run"
    static let labSortResult = "lab_sort_result"
    static let labChartStart = "lab_chart_start"
    static let labChartResult = "lab_chart_result"
    static let benchStatus = "bench_status"
    /// Appears (with `-bench 1`) in the frame after the first feed image is drawn.
    static let benchFeedReady = "bench_feed_ready"
}

/// Signpost names and the shared subsystem/category from spec/app-release1.md.
enum LensSignpost {
    static let subsystem = "dev.lens.bench"
    static let category = "scenario"

    static func metric(_ name: String) -> XCTOSSignpostMetric {
        XCTOSSignpostMetric(subsystem: subsystem, category: category, name: name)
    }
}

/// Base class: configuration, launch, `bench_status` checks and `LENS_NOTE` output.
/// Everything here runs outside measured blocks unless a comment says otherwise.
@MainActor
class LensTestCase: XCTestCase {
    static let foregroundTimeout: TimeInterval = 15
    static let elementTimeout: TimeInterval = 15

    // Set once in setUpWithError (which XCTest calls on the main thread) and only read afterwards.
    nonisolated(unsafe) private(set) var config: StackConfig!

    override func setUpWithError() throws {
        continueAfterFailure = false
        do {
            config = try StackConfig.fromEnvironment()
        } catch {
            // Print the reason where the parser and the person reading the log will see it.
            print("LENS_ERROR \(error)")
            throw error
        }
    }

    /// XCTest reports a missing app itself, within a second or two, as "Failed to launch <id>".
    /// Reword that one failure so the log says what to fix.
    override func record(_ issue: XCTIssue) {
        var issue = issue
        let text = issue.compactDescription
        if text.contains("Failed to launch") && !text.contains("Timed out")
            && (text.contains("returned nil") || text.contains("not installed") || text.contains("failed to find")) {
            issue.compactDescription = "app not installed or wrong bundle prefix (\(config?.bundleID ?? "?")): " + issue.compactDescription
        }
        super.record(issue)
    }

    // MARK: Notes

    /// One `LENS_NOTE key=value` line on stdout; `scripts/parse_results.py` reads these.
    func note(_ key: String, _ value: Any) {
        print("LENS_NOTE \(key)=\(value)")
    }

    // MARK: Elements

    func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Visible text of a text element. SwiftUI and React Native expose it as the label;
    /// some Flutter semantics nodes expose it as the value.
    func text(of element: XCUIElement) -> String {
        let label = element.label
        if !label.isEmpty { return label }
        return (element.value as? String) ?? ""
    }

    /// Fixed screen coordinate at the centre of `frame`, built from the screen origin so the
    /// measured block can tap it without looking the element up again.
    func fixedCoordinate(_ app: XCUIApplication, at point: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
    }

    func centre(of element: XCUIElement) -> CGPoint {
        CGPoint(x: element.frame.midX, y: element.frame.midY)
    }

    // MARK: Launch

    var launchArguments: [String] {
        var args = ["-bench", "1"]
        if let url = config.baseURL { args += ["-baseURL", url] }
        if config.stall { args += ["-stall", "1"] }
        return args
    }

    func makeApp() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: config.bundleID)
        app.launchArguments = launchArguments
        return app
    }

    /// Launches (or relaunches) the app and waits until it is in the foreground.
    /// Fails within `foregroundTimeout` with a plain reason when it does not get there.
    func launch(_ app: XCUIApplication) {
        app.launch()
        if !app.wait(for: .runningForeground, timeout: Self.foregroundTimeout) {
            XCTFail("app not installed or wrong bundle prefix: \(config.bundleID) is not in the foreground after \(Int(Self.foregroundTimeout)) s")
        }
    }

    /// Reads `bench_status`. Fails if it is missing or malformed.
    func benchStatus(_ app: XCUIApplication, timeout: TimeInterval = LensTestCase.elementTimeout) -> BenchStatus {
        let el = element(app, LensID.benchStatus)
        guard el.waitForExistence(timeout: timeout) else {
            XCTFail("bench_status not found: is this a release-1 build, and was it launched with -bench 1?")
            return BenchStatus(mode: "unknown", thermal: -1, last: -1, mem: -1)
        }
        let raw = text(of: el)
        guard let status = BenchStatus.parse(raw) else {
            XCTFail("bench_status text not parseable: '\(raw)' (expected mode=…;thermal=…;last=…;mem=…)")
            return BenchStatus(mode: "unknown", thermal: -1, last: -1, mem: -1)
        }
        return status
    }

    /// The shared start of every scenario: print the run notes, launch, refuse debug builds,
    /// record the thermal state before measuring.
    func launchAndCheck(test: String) -> XCUIApplication {
        note("stack", config.key)
        note("test", test)
        note("stall", config.stall ? 1 : 0)
        note("bundle_id", config.bundleID)
        note("iterations", config.iterations)
        if let url = config.baseURL { note("base_url", url) }

        // Fail fast when nothing is installed under this bundle id. Launching an unknown
        // bundle id can otherwise stall inside XCTest before our foreground check runs.
        let app = makeApp()
        if app.state == .unknown {
            XCTFail("app not installed or wrong bundle prefix: no app with bundle id \(config.bundleID)")
        }
        launch(app)

        let status = benchStatus(app)
        note("build_mode", status.mode)
        note("thermal_before", status.thermal)
        if status.mode != "release" {
            XCTFail("debug build: bench_status reports mode=\(status.mode); only Release builds may be measured")
        }
        return app
    }

    /// The shared end of every scenario: thermal state, memory and furthest card after measuring.
    func finish(_ app: XCUIApplication, includeLastRow: Bool = true) {
        let status = benchStatus(app)
        note("thermal_after", status.thermal)
        note("mem", status.mem)
        if includeLastRow { note("last_row", status.last) }
    }

    /// Measure options with the iteration count from `LENS_ITERATIONS`.
    func measureOptions(manual: Bool) -> XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = config.iterations
        if manual { options.invocationOptions = [.manuallyStart, .manuallyStop] }
        return options
    }

    /// Waits for the first feed card. Outside measured blocks only.
    @discardableResult
    func waitForFeed(_ app: XCUIApplication) -> XCUIElement {
        let card = element(app, LensID.feedCard(0))
        if !card.waitForExistence(timeout: Self.elementTimeout) {
            XCTFail("feed_card_0 did not appear within \(Int(Self.elementTimeout)) s: is the server reachable from the app?")
        }
        return card
    }

    /// Opens the Lab tab by identifier, falling back to the tab bar button labelled "Lab".
    func openLab(_ app: XCUIApplication) {
        let tab = element(app, LensID.tabLab)
        if tab.waitForExistence(timeout: 5) {
            tab.tap()
            note("tab_lab_found_by", "identifier")
        } else {
            let fallback = app.tabBars.buttons["Lab"]
            XCTAssertTrue(fallback.waitForExistence(timeout: 5), "tab_lab not found by identifier or by the label 'Lab'")
            fallback.tap()
            note("tab_lab_found_by", "label")
        }
    }

    /// Scrolls the current screen with short, slow drags until `element` is hittable.
    func scrollIntoView(_ app: XCUIApplication, _ element: XCUIElement, maxDrags: Int = 8) {
        guard element.waitForExistence(timeout: Self.elementTimeout) else {
            XCTFail("\(element.identifier.isEmpty ? "element" : element.identifier) not found")
            return
        }
        var drags = 0
        while !element.isHittable && drags < maxDrags {
            // Element below the middle of the screen: move content up; above: move it down.
            let below = element.frame.midY > app.frame.midY
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: below ? 0.7 : 0.45))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: below ? 0.45 : 0.7))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            drags += 1
        }
        XCTAssertTrue(element.isHittable, "element not hittable after \(maxDrags) drags")
    }
}
