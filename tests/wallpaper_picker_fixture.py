"""Private fixture helper replacing only the staged picker's CLI.

No subprocesses, no network, no real wallpapers, no compositor commands.
The real helper's parsing and subprocess contract are exercised by its own tests.
"""
import argparse
import json
from pathlib import Path
import time


def main():
    p = argparse.ArgumentParser()
    p.add_argument("action", choices=("list", "directory", "favorite", "apply", "preview"))
    p.add_argument("--directory")
    p.add_argument("--path")
    p.add_argument("--output")
    p.add_argument("--mode", default="dark")
    p.add_argument("--transition")
    args = p.parse_args()
    home = Path.home()
    if not (home / ".wallpaper-picker-fixture").is_file():
        raise SystemExit("refusing to run outside the private fixture HOME")
    state_file = home / "picker-state.json"
    state = json.loads(state_file.read_text())
    directory = Path(args.directory or state["directory"])
    files = sorted(directory.glob("*.png"))
    allowed = {str(f) for f in files}
    with (home / "picker-calls.jsonl").open("a") as out:
        out.write(json.dumps(vars(args)) + "\n")
    if args.action in ("favorite", "apply", "preview") and args.path not in allowed:
        print(json.dumps({"error": "fixture path not allowed"}))
        return 2
    if args.action == "directory":
        state["directory"] = str(directory)
    if args.action == "preview":
        # Deliberately different latency and colors, to exercise stale result
        # suppression when users click through wallpapers quickly.
        index = sorted(allowed).index(args.path)
        time.sleep(0.65 if index == 0 else 0.06)
        accent = ("#c989ff", "#82b2da", "#eca773", "#95c9a8", "#c2b5ae", "#f6d69d")[index % 6]
        dark = args.mode != "light"
        colors = {"bg": "#18222b" if dark else "#fffaf3", "surface": "#26343f" if dark else "#ebdfce",
                  "surface1": "#374955" if dark else "#e2d6c6", "fg": "#eef6fc" if dark else "#242b32",
                  "fgMuted": "#becdd5" if dark else "#575e65", "accent": accent, "accent2": "#b3b0ea",
                  "overlay": "#83939e", "sourceColor": accent, "green": "#95c9a8", "yellow": "#f6d69d",
                  "orange": "#eca773", "red": "#ee938d", "mauve": "#c989ff"}
        print(json.dumps({"palette": colors, "path": args.path, "mode": args.mode}))
        return 0
    if args.action == "favorite":
        if args.path in state["favorites"]:
            state["favorites"].remove(args.path)
        else:
            state["favorites"].append(args.path)
    if args.action == "apply":
        state["current"] = args.path
        state_file.write_text(json.dumps(state))
        print(json.dumps({"ok": True, "path": args.path, "current": args.path, "backend": "awww"}))
        return 0
    if args.action in ("directory", "favorite"):
        state_file.write_text(json.dumps(state))
    items = [{"path": str(f), "uri": f.as_uri(), "name": f.stem,
              "favorite": str(f) in state["favorites"], "current": str(f) == state["current"]}
             for f in files]
    print(json.dumps({"items": items, "directory": str(directory), "current": state["current"], "backend": "awww"}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
