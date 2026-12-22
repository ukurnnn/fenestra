"""Save and restore placement of existing Niri windows without launching programs."""
import argparse
from collections import Counter
import json
import os
from pathlib import Path
import socket


def request(message):
    with socket.socket(socket.AF_UNIX) as ipc:
        ipc.settimeout(4)
        ipc.connect(os.environ["NIRI_SOCKET"])
        ipc.sendall(json.dumps(message).encode() + b"\n")
        with ipc.makefile() as stream:
            reply = json.loads(stream.readline())
    if "Err" in reply:
        raise RuntimeError(reply["Err"])
    return reply["Ok"]


def snapshot():
    path = Path(os.environ["NIRI_SOCKET"])
    spaces = {w["id"]: w for w in request("Workspaces")["Workspaces"]}
    windows = []
    for window in request("Windows")["Windows"]:
        space = spaces.get(window.get("workspace_id"))
        if space and window.get("app_id"):
            windows.append(dict(id=window["id"], app=window["app_id"], pid=window.get("pid"),
                                workspace=space["id"], name=space.get("name")))
    return dict(version=1, instance=[path.name, path.stat().st_ino], windows=windows,
                spaces=[dict(id=s["id"], name=s.get("name")) for s in spaces.values()])


def plan(saved, current):
    same = saved["instance"] == current["instance"]
    before = Counter(w["app"] for w in saved["windows"])
    after = Counter(w["app"] for w in current["windows"])
    by_id = {w["id"]: w for w in current["windows"]}
    by_app = {w["app"]: w for w in current["windows"]}
    spaces = {s["id"] for s in current["spaces"]}
    # Duplicate names are not a safe cross-instance destination.
    name_counts = Counter(s["name"] for s in current["spaces"] if s["name"])
    named = {s["name"]: s["id"] for s in current["spaces"] if name_counts[s["name"]] == 1}
    for old in saved["windows"]:
        app = old["app"]
        if same:
            window = by_id.get(old["id"])
            if not window or window["app"] != app or window["pid"] != old["pid"]:
                continue
        elif before[app] == after[app] == 1:
            window = by_app[app]
        else:
            continue
        dest = old["workspace"] if same and old["workspace"] in spaces else named.get(old["name"])
        if dest is not None and window["workspace"] != dest:
            yield window["id"], dest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["save", "plan", "restore"])
    parser.add_argument("file", type=Path)
    args = parser.parse_args()
    current = snapshot()
    if args.action == "save":
        with args.file.open("x", encoding="utf-8") as out:
            os.fchmod(out.fileno(), 0o600)
            json.dump(current, out)
        print(len(current["windows"]), "windows saved")
        return
    saved = json.loads(args.file.read_text())
    if not isinstance(saved, dict) or saved.get("version") != 1:
        parser.error("unsupported snapshot version")
    moves = list(plan(saved, current))
    print(len(moves), "moves")
    for window, dest in moves:
        print("window", window, "-> workspace", dest)
        if args.action == "restore":
            request({"Action": {"MoveWindowToWorkspace": {
                "window_id": window, "reference": {"Id": dest}, "focus": False}}})


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError, TypeError) as error:
        raise SystemExit(str(error)) from error
