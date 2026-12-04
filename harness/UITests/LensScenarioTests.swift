import XCTest

/// The release-1 scenarios. One test per scenario; `scripts/run-benchmark.sh` runs one at a time with
/// `-only-testing:LensHarnessUITests/LensScenarioTests/<test>`.
///
/// Rule for every measured block: taps and swipes go to coordinates resolved before
/// `startMeasuring()`; inside the block the harness only sends input and sleeps.
final class LensScenarioTests: LensTestCase {

    /// PLAN.md "Each run": terminate, wait 10 s, then launch.
    static let coldLaunchWait: TimeInterval = 10
    /// PLAN.md "Metrics": open and close Photo detail 20 times.
    static let heroCycles = 20
    /// Time allowed for each hero transition to finish before the next tap.
    static let heroSettle: TimeInterval = 1.2
    static let filterWait: TimeInterval = 8
    static let sortWait: TimeInterval = 10
    /// 30 s of ticks plus margin for the first tick and the socket close.
    static let chartWait: TimeInterval = 33
    static let sortChecksum = "1310 / 2146139053 / 4294962121"

    // MARK: Cold launch

    /// Cold start to first responsive frame: `XCTApplicationLaunchMetric(waitUntilResponsive: true)`,
    /// logged as "Duration (ApplicationFirstFramePresentationResponsive)".
    func testColdLaunch() throws {
        let app = launchAndCheck(test: "cold_launch")
        // The launch metric times only the launch inside the block, so the terminate and the
        // 10 s rest do not count.
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)],
                options: measureOptions(manual: false)) {
            app.terminate()
            Thread.sleep(forTimeInterval: Self.coldLaunchWait)
            app.launch()
        }
        _ = app.wait(for: .runningForeground, timeout: Self.foregroundTimeout)
        finish(app, includeLastRow: false)
    }

    // MARK: Feed ready

    /// Cold start to content. `feed_ready` is a signpost *event*; `XCTOSSignpostMetric` only
    /// measures intervals, so XCTest cannot time it. Fallback: wall clock (`XCTClockMetric`) from
    /// `launch()` until feed card 0 shows an image in the accessibility tree (or, if the stack does not
    /// expose the image, until card 0 exists). The exact event time is in the xctrace recording
    /// (`--trace`), not in this number.
    func testFeedReady() throws {
        let app = launchAndCheck(test: "feed_ready")
        waitForFeed(app)  // first launch also warms the disk cache
        var signal = "image"
        measure(metrics: [XCTClockMetric()], options: measureOptions(manual: true)) {
            app.terminate()
            Thread.sleep(forTimeInterval: 2)
            startMeasuring()
            app.launch()
            // Polling here is the fallback's cost: the end time is when XCUITest sees the image,
            // a little after the app drew it.
            let card = element(app, LensID.feedCard(0))
            let image = card.descendants(matching: .image).firstMatch
            let cardSeen = card.waitForExistence(timeout: Self.elementTimeout)
            if cardSeen && !image.waitForExistence(timeout: 3) { signal = "card" }
            stopMeasuring()
            if !cardSeen { XCTFail("feed_card_0 did not appear within \(Int(Self.elementTimeout)) s") }
        }
        note("feed_ready_signal", signal)
        finish(app, includeLastRow: false)
    }

    // MARK: Feed scroll

    /// Scroll smoothness, memory and CPU over the fixed swipe script.
    ///
    /// ONE measured scroll per test run, on a freshly launched process: `XCTMemoryMetric` and
    /// `XCTCPUMetric` bind to the app's first process and do not follow a relaunch inside
    /// `measure` (seen on the Simulator: "Unable to reset the peak interval footprint of pid <old pid>").
    /// So "relaunch per iteration" is done by running this test once per iteration:
    /// `run-benchmark.sh feed_scroll` repeats it `--iterations` times and the parser merges the values.
    ///
    /// XCTest runs a measure block once more than `iterationCount` and discards the first run.
    /// The first invocation is therefore an empty warm-up, so the measured one starts at card 0.
    func testFeedScroll() throws {
        let app = launchAndCheck(test: "feed_scroll")
        waitForFeed(app)
        Thread.sleep(forTimeInterval: 1)  // let the first images settle
        let script = SwipeScript(swipes: config.swipes)
        note("swipes", script.swipes)
        note("swipe_pause", script.pause)
        let resolved = script.resolve(in: app)

        let metrics: [XCTMetric] = [
            LensSignpost.metric("feed_scroll"),
            XCTMemoryMetric(application: app),
            XCTCPUMetric(application: app),
        ]
        let options = measureOptions(manual: true)
        options.iterationCount = 1
        var invocation = 0
        var scrolled = false
        measure(metrics: metrics, options: options) {
            defer { invocation += 1 }
            if invocation == 0 {
                // XCTest's discarded warm-up run: measure nothing, keep the feed at card 0.
                startMeasuring()
                stopMeasuring()
                return
            }
            startMeasuring()
            resolved.run()
            stopMeasuring()
            scrolled = true

            let status = benchStatus(app)
            note("last_row", status.last)
            note("mem_after_scroll_mb", status.mem)
            note("thermal_during", status.thermal)
        }
        note("measure_invocations", invocation)
        XCTAssertTrue(scrolled, "the measure block ran only \(invocation) time(s); the scroll was never measured")
        finish(app, includeLastRow: false)
    }

    // MARK: Hero

    /// Transition smoothness: open card 0 and close it, `heroCycles` times per iteration,
    /// measured on the `hero` animation interval.
    func testHero() throws {
        let app = launchAndCheck(test: "hero")
        let card = waitForFeed(app)
        Thread.sleep(forTimeInterval: 1)

        // Resolve both tap points once: the card, then (after opening it once) the close button.
        let cardTap = fixedCoordinate(app, at: centre(of: card))
        cardTap.tap()
        let close = element(app, LensID.detailClose)
        XCTAssertTrue(close.waitForExistence(timeout: Self.elementTimeout), "detail_close did not appear after tapping feed_card_0")
        Thread.sleep(forTimeInterval: Self.heroSettle)
        let closeTap = fixedCoordinate(app, at: centre(of: close))
        closeTap.tap()
        Thread.sleep(forTimeInterval: Self.heroSettle)
        XCTAssertFalse(element(app, LensID.detailScreen).exists, "detail_screen still open after tapping detail_close")
        note("hero_cycles", Self.heroCycles)

        measure(metrics: [LensSignpost.metric("hero")], options: measureOptions(manual: true)) {
            startMeasuring()
            for _ in 0..<Self.heroCycles {
                cardTap.tap()
                Thread.sleep(forTimeInterval: Self.heroSettle)
                closeTap.tap()
                Thread.sleep(forTimeInterval: Self.heroSettle)
            }
            stopMeasuring()
            XCTAssertFalse(element(app, LensID.detailScreen).exists, "a hero cycle did not return to the feed")
        }
        finish(app, includeLastRow: false)
    }

    // MARK: Lab

    func testLabFilter() throws {
        runLab(test: "lab_filter", signpost: "lab_filter", button: LensID.labFilterRun,
               result: LensID.labFilterResult, wait: Self.filterWait) { text in
            text.contains("ms")
        }
    }

    func testLabSortUI() throws {
        runLab(test: "lab_sort_ui", signpost: "lab_sort_ui", button: LensID.labSortUIRun,
               result: LensID.labSortResult, wait: Self.sortWait) { [checksum = Self.sortChecksum] text in
            text.contains(checksum)
        }
    }

    func testLabSortBackground() throws {
        runLab(test: "lab_sort_bg", signpost: "lab_sort_bg", button: LensID.labSortBGRun,
               result: LensID.labSortResult, wait: Self.sortWait) { [checksum = Self.sortChecksum] text in
            text.contains(checksum)
        }
    }

    func testLabChart() throws {
        runLab(test: "lab_chart", signpost: "lab_chart", button: LensID.labChartStart,
               result: LensID.labChartResult, wait: Self.chartWait) { text in
            text.contains("received") && text.contains("drawn")
        } afterIteration: { text in
            let received = Self.firstInt(after: "received", in: text)
            let drawn = Self.firstInt(after: "drawn", in: text)
            if let received { self.note("chart_received", received) }
            if let drawn { self.note("chart_drawn", drawn) }
            if let drawn { self.note("chart_dropped", 1800 - drawn) }
        }
    }

    /// Shared Lab flow: open the Lab tab, then per iteration resolve the button's coordinate,
    /// tap it inside the measured window, wait a fixed time, and check the result text afterwards.
    private func runLab(test: String, signpost: String, button: String, result: String, wait: TimeInterval,
                        isDone: @escaping (String) -> Bool,
                        afterIteration: ((String) -> Void)? = nil) {
        let app = launchAndCheck(test: test)
        openLab(app)
        Thread.sleep(forTimeInterval: 3)  // the Lab image decodes on first appearance (not timed)
        note("lab_wait_s", wait)

        var invocation = 0
        measure(metrics: [LensSignpost.metric(signpost)], options: measureOptions(manual: true)) {
            // XCTest discards its first invocation; its notes are labelled so the parser skips them.
            let warmup = invocation == 0
            invocation += 1
            let target = element(app, button)
            scrollIntoView(app, target)
            let tap = fixedCoordinate(app, at: centre(of: target))

            startMeasuring()
            tap.tap()
            Thread.sleep(forTimeInterval: wait)
            stopMeasuring()

            let resultElement = element(app, result)
            if !resultElement.waitForExistence(timeout: 2) { scrollIntoView(app, resultElement) }
            var text = self.text(of: resultElement)
            if !isDone(text) {
                // Distinguish "slow" from "broken": did it finish after the window closed?
                let deadline = Date().addingTimeInterval(30)
                while !isDone(text) && Date() < deadline {
                    Thread.sleep(forTimeInterval: 1)
                    text = self.text(of: resultElement)
                }
                if isDone(text) {
                    XCTFail("\(result) finished after the \(Int(wait)) s measured window; the signpost fell outside it. Result: '\(text)'")
                } else {
                    XCTFail("\(result) not as expected after \(Int(wait) + 30) s: '\(text)'")
                }
            }
            note("\(test)_result", "\"\(text)\"")
            if warmup { note("warmup_iteration", 1) } else { afterIteration?(text) }
            note("thermal_during", benchStatus(app).thermal)
        }
        finish(app, includeLastRow: false)
    }

    nonisolated static func firstInt(after word: String, in text: String) -> Int? {
        guard let range = text.range(of: word) else { return nil }
        let digits = text[range.upperBound...].drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits)
    }
}
