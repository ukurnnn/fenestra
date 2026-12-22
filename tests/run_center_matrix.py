#!/usr/bin/env python3
"""Measure Qt submissions in a caller-supplied, disposable Wayland session."""
import argparse
import itertools
import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import tempfile

from qml_fixture import stage_fixture


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--isolated-wayland", action="store_true", required=True,
                        help="confirm WAYLAND_DISPLAY and D-Bus point to a disposable session")
    parser.add_argument("--repeats", type=int, default=3)
    args = parser.parse_args()
    if not 1 <= args.repeats <= 10:
        parser.error("--repeats must be between 1 and 10")
    if not all(os.getenv(k) for k in ("WAYLAND_DISPLAY", "XDG_RUNTIME_DIR", "DBUS_SESSION_BUS_ADDRESS")):
        parser.error("requires a disposable compositor and D-Bus session")
    base = Path(__file__).resolve().parents[1] / "shell"
    for style, scale in itertools.product(("glass", "material", "classic"), (1.0, 1.5)):
        samples = []
        for _ in range(args.repeats):
            with tempfile.TemporaryDirectory(prefix="fenestra-center-") as tmp:
                home = Path(tmp)
                config = home / "config"
                shell = shutil.copytree(base, config / "quickshell")
                for name, changes in (("ui-style", dict(uiStyle=style)), ("font-config", dict(scale=scale))):
                    settings = json.loads((shell / (name + ".default.json")).read_text())
                    settings.update(changes)
                    (shell / (name + ".json")).write_text(json.dumps(settings))
                entry = stage_fixture(shell, "benchmark-center.qml")
                env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                           XDG_CACHE_HOME=str(home / "cache"), XDG_DATA_HOME=str(home / "data"),
                           XDG_STATE_HOME=str(home / "state"), FENESTRA_NIRI_GLASS="0",
                           FENESTRA_SHORT_BENCHMARK="1", FENESTRA_EXPECT_STYLE=style,
                           FENESTRA_EXPECT_SCALE=str(scale), QT_QPA_PLATFORM="wayland")
                proc = subprocess.run(["qs", "-p", str(entry)], cwd=home, env=env,
                                      capture_output=True, text=True, timeout=30)
                log = proc.stdout + proc.stderr
                idle = re.search(r"MEASURE idle\s+(\d+)", log)
                active = re.search(r"MEASURE end\s+(\d+)\s+(\d+|n/a)", log)
                if proc.returncode or not idle or not active or int(active[1]) == 0:
                    raise RuntimeError(f"{style}, {scale}: benchmark failed:\n{log}")
                samples.append(dict(idle_frames=int(idle[1]), active_frames=int(active[1]),
                                    p95_ms=int(active[2]) if active[2] != "n/a" else None))
        def median(key):
            values = [sample[key] for sample in samples if sample[key] is not None]
            return statistics.median(values) if values else None
        print(json.dumps(dict(style=style, scale=scale, samples=samples,
                              median={k: median(k) for k in samples[0]})), flush=True)


if __name__ == "__main__":
    main()
