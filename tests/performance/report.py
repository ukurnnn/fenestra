"""Validate a completed matrix and print a Markdown comparison table."""
from argparse import ArgumentParser
from itertools import product
from pathlib import Path
from statistics import median
import json
import math


def rows(records):
    setup = [r for r in records if r["kind"] == "setup"]
    if len(setup) != 1 or setup[0].get("smoke") or setup[0].get("lifecycle"):
        raise ValueError("one complete non-smoke matrix is required")
    repeats = setup[0]["repeats"]
    ns = setup[0]["navigation_count"]
    if repeats not in (1, 2, 3) or ns != 6:
        raise ValueError("unexpected workload")
    sizes = ((936, 1000), (1920, 1080))
    outputs = [tuple(r["size"]) for r in records if r["kind"] == "output"]
    if sorted(outputs) != sorted(sizes):
        raise ValueError("incomplete or duplicated virtual output records")
    order = list(product(sizes, ("glass", "material", "classic"), (1.0, 1.5)))
    expected = {(size, style, scale, i) for size, style, scale in order for i in range(1, repeats+1)}
    grouped = {k: [] for k in order}
    for r in records:
        if r["kind"] != "trial":
            continue
        key = (tuple(r["size"]), r["style"], r["scale"])
        trial = key + (r["repeat"],)
        if trial not in expected:
            raise ValueError("unexpected or repeated trial: "+str(trial))
        expected.remove(trial)
        if len(r["route_ready_ms"]) != ns or not all(
                math.isfinite(v) and v >= 0 for v in r["route_ready_ms"]):
            raise ValueError("missing or invalid route timings")
        for period in ("idle", "active"):
            if not all(math.isfinite(r[period][m]) and r[period][m] >= 0 for m in
                       ("seconds", "cpu_pct_one_core", "rss_mib", "pss_mib", "qt_submissions")):
                raise ValueError("invalid process metrics")
        grouped[key].append(r)
    if expected:
        raise ValueError(f"{len(expected)} trial(s) missing")
    for (size, style, scale), trials in grouped.items():
        def pair(metric):
            return " / ".join(f"{median(r[mode][metric] for r in trials):.1f}" for mode in ("idle", "active"))
        yield (f"{size[0]}×{size[1]}", style, f"{100 * scale:.0f}%", pair("cpu_pct_one_core"),
               pair("rss_mib"), pair("pss_mib"), pair("qt_submissions"),
               f"{median(v for r in trials for v in r['route_ready_ms']):.1f}")


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("jsonl", type=Path)
    args = parser.parse_args()
    data = [json.loads(line) for line in args.jsonl.read_text().splitlines() if line.strip()]
    summary = list(rows(data))
    print("| Output | Style | UI scale | CPU % (idle / active) | RSS MiB | PSS MiB | Qt submissions | Route ready ms |")
    print("|---|---|---:|---:|---:|---:|---:|---:|")
    for row in summary:
        print("| "+" | ".join(row)+" |")


if __name__ == "__main__":
    main()
