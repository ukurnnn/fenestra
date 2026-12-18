#!/usr/bin/env python3
"""Print a Niri `binds` block that drives Fenestra over Quickshell IPC.

Usage:
    python3 tools/niri-binds.py                 # Mod+… keys
    python3 tools/niri-binds.py --mod Super     # use Super instead of Mod
    python3 tools/niri-binds.py >> ~/.config/niri/config.kdl   # then merge by hand

Paste the output into your Niri config (merge into an existing binds block
rather than adding a second one). Keys that already exist in your config will
conflict, so check the output first.
"""
import sys

# (key, ipc target, ipc function, extra args)
BINDS = [
    ("Mod+A", "controlcenter", "toggle", []),
    ("Mod+Shift+A", "controlcenter", "open", ["general"]),
    ("Mod+Space", "launcher", "toggle", []),
    ("Mod+V", "clipboard", "toggle", []),
    ("Mod+Shift+N", "notifications", "open", []),
    ("Mod+Shift+D", "dnd", "toggle", []),
    ("Mod+Shift+S", "style", "cycle", []),
    ("Mod+Alt+L", "lock", "lock", []),
    ("Mod+Shift+L", "lock", "lock", []),
    ("Mod+Alt+C", "calendar", "toggle", []),
    ("Print", "screenshot", "captureArea", []),
    ("Mod+Print", "screenshot", "captureScreen", []),
    ("Mod+Shift+Print", "screenshot", "captureWindow", []),
    ("Mod+Alt+R", "screenshot", "recordToggle", []),
]


def kdl_quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def render(mod="Mod"):
    rows = []
    for key, target, func, args in BINDS:
        if key.startswith("Mod+"):
            key = mod + key[3:]
        words = ["qs", "ipc", "call", target, func] + args
        rows.append((key, "spawn " + " ".join(kdl_quote(w) for w in words)))
    width = max(len(key) for key, _ in rows)
    lines = ["binds {"]
    lines += ["    %s { %s; }" % (key.ljust(width), spawn) for key, spawn in rows]
    lines.append("}")
    return "\n".join(lines) + "\n"


def main(argv):
    mod = "Mod"
    if argv[:1] == ["--mod"] and len(argv) == 2:
        mod = argv[1]
    elif argv:
        print(__doc__.strip(), file=sys.stderr)
        return 1
    if mod not in ("Mod", "Super", "Alt", "Ctrl", "Shift"):
        print("unknown modifier: " + mod, file=sys.stderr)
        return 1
    sys.stdout.write(render(mod))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
