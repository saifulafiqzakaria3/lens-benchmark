#!/usr/bin/env python3
"""Turn harness logs into one CSV.

Reads the XCTest lines

    ... measured [CPU Time, s] average: 0.812, relative standard deviation: 3.1%, values: [0.80, ...], ...

and the harness's own lines

    LENS_NOTE key=value

from one or more `xcodebuild test` logs, and writes

    stack,scenario,stall,metric,unit,average,values,valid

A metric the scenario should have produced but did not is written as a row whose `metric`
column is `MISSING:<name>`. A missing metric is a finding, not an error: the exit code stays 0.

A run is invalid (valid=0) when any thermal note (thermal_before, thermal_during, thermal_after)
is 2 (serious) or higher, when the build is not a Release build, or when the XCTest case failed.

Python 3.9, standard library only.

Usage:
    scripts/parse_results.py LOG [LOG ...] [-o OUT.csv]
"""
import argparse
import csv
import io
import re
import sys
from typing import Dict, Iterable, List

# Scenario name (from `LENS_NOTE test=...`) -> metrics the run must contain.
# XCTest labels a signpost metric "<Measure> (<signpost name>)". These names follow the
# XCTest labels seen on the Simulator; confirm them against the first device log and edit here.
EXPECTED: Dict[str, List[str]] = {
    "cold_launch": ["Duration (ApplicationFirstFramePresentationResponsive)"],
    "feed_ready": ["Clock Monotonic Time"],
    "feed_scroll": [
        "Duration (feed_scroll)",
        "Hitch Time Ratio (feed_scroll)",
        "Memory Peak Physical",
        "CPU Time",
        "last_row",
    ],
    "hero": ["Duration (hero)", "Hitch Time Ratio (hero)"],
    "lab_filter": ["Duration (lab_filter)"],
    "lab_sort_ui": ["Duration (lab_sort_ui)"],
    "lab_sort_bg": ["Duration (lab_sort_bg)"],
    "lab_chart": ["Duration (lab_chart)", "Hitch Time Ratio (lab_chart)", "chart_drawn"],
}

# Notes that repeat once per iteration and are reported as metrics: note key -> unit.
NOTE_METRICS: Dict[str, str] = {
    "last_row": "card",
    "mem_after_scroll_mb": "MB",
    "chart_received": "count",
    "chart_drawn": "count",
    "chart_dropped": "count",
}

THERMAL_LIMIT = 2  # ProcessInfo.ThermalState.serious

CSV_HEADER = ["stack", "scenario", "stall", "metric", "unit", "average", "values", "valid"]

METRIC_RE = re.compile(
    r"measured \[(?P<label>[^\]]+)\] average: (?P<average>[-+0-9.eE]+),"
    r".*?values: \[(?P<values>[^\]]*)\]"
)
NOTE_RE = re.compile(r"^LENS_NOTE (?P<key>[A-Za-z0-9_.-]+)=(?P<value>.*)$")
FAILED_RE = re.compile(r"Test Case '.*' failed \(")


def _split_label(label: str):
    """'Hitch Time Ratio (feed_scroll), ms per s' -> ('Hitch Time Ratio (feed_scroll)', 'ms per s')."""
    if ", " in label:
        name, unit = label.rsplit(", ", 1)
        return name.strip(), unit.strip()
    return label.strip(), ""


def _numbers(text: str) -> List[float]:
    return [float(v) for v in text.replace(" ", "").split(",") if v]


def parse_log(text: str) -> dict:
    """Parse one harness log.

    Returns {"notes": {key: last value}, "note_values": {key: [all values]},
             "metrics": [{"name", "unit", "average", "values"}], "valid": bool,
             "invalid_reasons": [str], "missing": [str], "failed": bool}.
    """
    notes: Dict[str, str] = {}
    note_values: Dict[str, List[str]] = {}
    metrics: List[dict] = []
    failed = False

    for raw in text.splitlines():
        line = raw.strip()
        note = NOTE_RE.match(line)
        if note:
            key, value = note.group("key"), note.group("value").strip()
            notes[key] = value
            note_values.setdefault(key, []).append(value)
            continue
        metric = METRIC_RE.search(line)
        if metric:
            name, unit = _split_label(metric.group("label"))
            values = _numbers(metric.group("values"))
            same = [m for m in metrics if m["name"] == name and m["unit"] == unit]
            if same:
                # The same metric again: feed_scroll runs its test once per iteration and
                # appends every run to one log. Merge the values and recompute the average.
                same[0]["values"].extend(values)
                same[0]["average"] = sum(same[0]["values"]) / len(same[0]["values"])
            else:
                metrics.append({
                    "name": name,
                    "unit": unit,
                    "average": float(metric.group("average")),
                    "values": values,
                })
            continue
        if FAILED_RE.search(line):
            failed = True

    # Per-iteration notes become metric rows.
    for key, unit in NOTE_METRICS.items():
        raw_values = note_values.get(key, [])
        values = []
        for v in raw_values:
            try:
                values.append(float(v))
            except ValueError:
                pass
        if values:
            metrics.append({
                "name": key,
                "unit": unit,
                "average": sum(values) / len(values),
                "values": values,
            })

    # XCTest names app-bound metrics after the target, e.g. "CPU Time (rn)" for dev.lens.rn.
    # Strip that suffix so names are the same for every stack.
    stack_suffix = " ({})".format(notes.get("stack", "")) if notes.get("stack") else None
    if stack_suffix:
        for m in metrics:
            if m["name"].endswith(stack_suffix):
                m["name"] = m["name"][: -len(stack_suffix)]

    reasons: List[str] = []
    for key, values in note_values.items():
        if not key.startswith("thermal"):
            continue
        for v in values:
            try:
                if int(v) >= THERMAL_LIMIT:
                    reasons.append("{}={}".format(key, v))
            except ValueError:
                pass
    mode = notes.get("build_mode")
    if mode is not None and mode != "release":
        reasons.append("build_mode={}".format(mode))
    if failed:
        reasons.append("test failed")

    scenario = notes.get("test", "")
    present = {m["name"] for m in metrics}
    missing = [name for name in EXPECTED.get(scenario, []) if name not in present]

    return {
        "notes": notes,
        "note_values": note_values,
        "metrics": metrics,
        "valid": not reasons,
        "invalid_reasons": reasons,
        "missing": missing,
        "failed": failed,
    }


def _fmt(x: float) -> str:
    return ("%.6f" % x).rstrip("0").rstrip(".") if x == x else "nan"


def rows_for(result: dict) -> List[List[str]]:
    notes = result["notes"]
    stack = notes.get("stack", "")
    scenario = notes.get("test", "")
    stall = notes.get("stall", "")
    valid = "1" if result["valid"] else "0"
    rows = []
    for m in result["metrics"]:
        rows.append([stack, scenario, stall, m["name"], m["unit"], _fmt(m["average"]),
                     " ".join(_fmt(v) for v in m["values"]), valid])
    for name in result["missing"]:
        rows.append([stack, scenario, stall, "MISSING:" + name, "", "", "", valid])
    return rows


def write_csv(results: Iterable[dict], out) -> None:
    writer = csv.writer(out, lineterminator="\n")
    writer.writerow(CSV_HEADER)
    for result in results:
        writer.writerows(rows_for(result))


def main(argv: List[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("logs", nargs="+", help="xcodebuild test logs written by run-benchmark.sh")
    parser.add_argument("-o", "--output", help="CSV file to write (default: stdout)")
    args = parser.parse_args(argv)

    results = []
    for path in args.logs:
        with io.open(path, encoding="utf-8", errors="replace") as f:
            result = parse_log(f.read())
        results.append(result)
        if result["missing"]:
            sys.stderr.write("{}: missing {}\n".format(path, ", ".join(result["missing"])))
        if not result["valid"]:
            sys.stderr.write("{}: invalid ({})\n".format(path, "; ".join(result["invalid_reasons"])))

    if args.output:
        with io.open(args.output, "w", encoding="utf-8", newline="") as out:
            write_csv(results, out)
    else:
        write_csv(results, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
