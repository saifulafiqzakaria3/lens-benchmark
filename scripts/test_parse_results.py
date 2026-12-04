import csv
import io
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from parse_results import parse_log, write_csv  # noqa: E402

LINE = ("Test Case '-[LensHarnessUITests.LensScenarioTests testFeedScroll]' measured [CPU Time, s] "
        "average: 0.812, relative standard deviation: 3.1%, values: [0.80, 0.85, 0.79, 0.81, 0.81], "
        "performanceMetricID:com.apple.dt.XCTMetric_CPU.time, baselineName: \"\", baselineAverage: , "
        "polarity: prefers smaller, maxPercentRegression: 10.000%, maxPercentRelativeStandardDeviation: 10.000%, "
        "maxRegression: 0.000, maxStandardDeviation: 0.000")

HITCH = ("Test Case '-[LensHarnessUITests.LensScenarioTests testFeedScroll]' measured "
         "[Hitch Time Ratio (feed_scroll), ms per s] average: 4.200, relative standard deviation: 10.0%, "
         "values: [4.0, 4.4], performanceMetricID:com.apple.dt.XCTMetric_OSSignpost-feed_scroll.hitchTimeRatio")


class ParseLogTests(unittest.TestCase):
    def test_metric_line(self):
        m = parse_log(LINE)["metrics"][0]
        self.assertEqual((m["name"], m["unit"], m["average"]), ("CPU Time", "s", 0.812))
        self.assertEqual(m["values"], [0.80, 0.85, 0.79, 0.81, 0.81])

    def test_signpost_metric_label_with_parentheses(self):
        m = parse_log(HITCH)["metrics"][0]
        self.assertEqual((m["name"], m["unit"]), ("Hitch Time Ratio (feed_scroll)", "ms per s"))
        self.assertEqual(m["values"], [4.0, 4.4])

    def test_repeated_metric_lines_are_merged(self):
        second = LINE.replace("average: 0.812", "average: 1.0").replace(
            "values: [0.80, 0.85, 0.79, 0.81, 0.81]", "values: [1.0]")
        r = parse_log(LINE + "\n" + second)
        cpu = [m for m in r["metrics"] if m["name"] == "CPU Time"]
        self.assertEqual(len(cpu), 1)
        self.assertEqual(cpu[0]["values"], [0.80, 0.85, 0.79, 0.81, 0.81, 1.0])
        self.assertAlmostEqual(cpu[0]["average"], 5.06 / 6)

    def test_stack_suffix_is_stripped(self):
        line = LINE.replace("[CPU Time, s]", "[CPU Time (rn), s]")
        r = parse_log("LENS_NOTE stack=rn\nLENS_NOTE test=feed_scroll\n" + line)
        self.assertEqual(r["metrics"][0]["name"], "CPU Time")
        self.assertNotIn("CPU Time", r["missing"])

    def test_notes(self):
        r = parse_log("LENS_NOTE stack=flutter\nLENS_NOTE build_mode=release\n")
        self.assertEqual(r["notes"], {"stack": "flutter", "build_mode": "release"})

    def test_repeated_note_becomes_metric(self):
        r = parse_log("LENS_NOTE last_row=212\nLENS_NOTE last_row=230\n")
        m = [m for m in r["metrics"] if m["name"] == "last_row"][0]
        self.assertEqual((m["unit"], m["average"], m["values"]), ("card", 221.0, [212.0, 230.0]))

    def test_missing_metric_is_reported(self):
        r = parse_log("LENS_NOTE test=feed_scroll\n" + LINE)
        self.assertIn("Hitch Time Ratio (feed_scroll)", r["missing"])
        self.assertNotIn("CPU Time", r["missing"])

    def test_missing_metric_becomes_csv_row(self):
        r = parse_log("LENS_NOTE stack=rn\nLENS_NOTE test=hero\nLENS_NOTE stall=0\n")
        out = io.StringIO()
        write_csv([r], out)
        rows = list(csv.reader(io.StringIO(out.getvalue())))
        self.assertEqual(rows[0], ["stack", "scenario", "stall", "metric", "unit", "average", "values", "valid"])
        self.assertIn(["rn", "hero", "0", "MISSING:Duration (hero)", "", "", "", "1"], rows)

    def test_thermal_flag(self):
        self.assertFalse(parse_log("LENS_NOTE thermal_before=0\nLENS_NOTE thermal_after=2\n")["valid"])
        self.assertFalse(parse_log("LENS_NOTE thermal_before=0\nLENS_NOTE thermal_during=3\n")["valid"])
        self.assertTrue(parse_log("LENS_NOTE thermal_before=0\nLENS_NOTE thermal_after=1\n")["valid"])

    def test_debug_build_and_failed_test_are_invalid(self):
        self.assertFalse(parse_log("LENS_NOTE build_mode=debug\n")["valid"])
        failed = "Test Case '-[LensHarnessUITests.LensScenarioTests testHero]' failed (12.3 seconds).\n"
        self.assertFalse(parse_log(failed)["valid"])

    def test_csv_values(self):
        r = parse_log("LENS_NOTE stack=swiftui\nLENS_NOTE test=feed_scroll\nLENS_NOTE stall=1\n" + LINE)
        out = io.StringIO()
        write_csv([r], out)
        rows = list(csv.reader(io.StringIO(out.getvalue())))
        self.assertIn(["swiftui", "feed_scroll", "1", "CPU Time", "s", "0.812", "0.8 0.85 0.79 0.81 0.81", "1"], rows)


if __name__ == "__main__":
    unittest.main()
