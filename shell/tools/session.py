"""Save and restore placement of existing Niri or Hyprland windows without launching programs."""
import argparse
from collections import Counter
import json
import os
from pathlib import Path
import re
import socket
import stat

if __package__:
    from . import hypr_ipc
else:
    import hypr_ipc


class BackendMismatch(ValueError):
    """IDs and workspace names are not portable across compositor families."""


def _uint(value):
    return type(value) is int and 0 <= value < 2 ** 64


def _label(value):
    return isinstance(value, str) and 0 < len(value) <= 512 and value.isprintable()


def _address(value):
    return isinstance(value, str) and bool(re.fullmatch(r"0x[0-9A-Fa-f]{1,16}", value)) and int(value, 16) != 0


def _workspace_id(value):
    # Hyprland uses negative native IDs for named and special workspaces.
    if type(value) is int:
        return -(2**31) <= value < 2**31 and value not in (0, -1)
    if not _label(value):
        return False
    try:
        return value == hypr_ipc.workspace_selector({"address": value})
    except ValueError:
        return False


def normalize(data):
    """Validate both old Niri v1 files and tagged Hyprland v2 files before planning."""
    if not isinstance(data, dict) or type(data.get("version")) is not int:
        raise ValueError("invalid session snapshot")
    version = data["version"]
    hypr = version == 2 and data.get("compositor") == "hyprland"
    if not hypr and not (version == 1 and data.get("compositor", "niri") == "niri"):
        raise ValueError("unsupported session snapshot")
    ident = _workspace_id if hypr else _uint
    instance = data.get("instance")
    if not isinstance(instance, list) or len(instance) != 2 or not _label(instance[0]) or not _uint(instance[1]):
        raise ValueError("invalid compositor instance")
    result = dict(version=version, instance=instance)
    if hypr:
        result["compositor"] = "hyprland"
    for key in ("spaces", "windows"):
        source = data.get(key)
        if not isinstance(source, list) or len(source) > 2048:
            raise ValueError("invalid session records")
        seen, rows = set(), []
        for record in source:
            check_id = _address if hypr and key == "windows" else ident
            if (not isinstance(record, dict) or not check_id(record.get("id")) or record["id"] in seen
                    or (record.get("name") is not None and not _label(record["name"]))):
                raise ValueError("invalid or duplicate session record")
            seen.add(record["id"])
            row = dict(id=record["id"], name=record.get("name"))
            if key == "windows":
                if (not _label(record.get("app")) or not ident(record.get("workspace"))
                        or (record.get("pid") is not None and not _uint(record["pid"]))):
                    raise ValueError("invalid window record")
                row.update(app=record["app"], workspace=record["workspace"], pid=record.get("pid"))
                if hypr and "stable" in record:
                    if not _label(record["stable"]):
                        raise ValueError("invalid window identity")
                    row["stable"] = record["stable"]
            rows.append(row)
        result[key] = rows
    return result


def _instance(backend):
    if backend == "hyprland":
        path = hypr_ipc.hypr_socket_path()
        name = path.parent.name
    elif backend == "niri":
        path = Path(os.environ["NIRI_SOCKET"])
        name = path.name
    else:
        raise RuntimeError("no supported compositor session")
    info = path.lstat()
    if not path.is_absolute() or not stat.S_ISSOCK(info.st_mode) or info.st_uid != os.getuid():
        raise ValueError("invalid compositor socket")
    return [name, info.st_ino]


def niri_request(message, expected=None):
    with socket.socket(socket.AF_UNIX) as ipc:
        ipc.settimeout(4)
        ipc.connect(os.environ["NIRI_SOCKET"])
        if expected is not None and _instance("niri") != expected:
            raise RuntimeError("compositor changed before window move")
        ipc.sendall(json.dumps(message).encode() + b"\n")
        with ipc.makefile() as stream:
            reply = json.loads(stream.readline())
    if "Err" in reply:
        raise RuntimeError(reply["Err"])
    return reply["Ok"]


def snapshot():
    backend = hypr_ipc.selected_backend()
    instance = _instance(backend)
    if backend == "niri":
        spaces = {s["id"]: s.get("name") for s in niri_request("Workspaces")["Workspaces"]}
        windows = [dict(id=w["id"], app=w["app_id"], pid=w.get("pid"),
                        workspace=w["workspace_id"], name=spaces[w["workspace_id"]])
                   for w in niri_request("Windows")["Windows"] if w.get("workspace_id") in spaces and w.get("app_id")]
        result = dict(version=1)
    else:
        spaces = {}
        for s in hypr_ipc.query("workspaces"):
            ref = hypr_ipc.workspace_ref(s)
            if ref is None:
                continue
            try:
                hypr_ipc.workspace_selector(s)
            except ValueError:
                continue  # Cannot faithfully express this destination on the active protocol.
            spaces[ref] = s.get("name")
        windows = []
        for w in hypr_ipc.query("clients"):
            if not isinstance(w, dict):
                raise ValueError("invalid compositor client")
            address = w.get("address")
            workspace = hypr_ipc.workspace_ref(w.get("workspace") or {})
            app = w.get("class") or w.get("initialClass")
            if not (w.get("mapped") is True and _address(address) and app and workspace in spaces):
                continue
            row = dict(id=address, app=app, pid=w.get("pid"), workspace=workspace, name=spaces[workspace])
            stable = w.get("stableId")
            if _label(stable):
                row["stable"] = stable
            windows.append(row)
        result = dict(version=2, compositor="hyprland")
    if instance != _instance(backend):
        raise RuntimeError("compositor changed during snapshot")
    return normalize(dict(result, instance=instance, windows=windows,
                          spaces=[dict(id=k, name=v) for k, v in spaces.items()]))


def plan(saved, current):
    if saved.get("compositor", "niri") != current.get("compositor", "niri"):
        raise BackendMismatch("the snapshot belongs to another compositor")
    same = saved["instance"] == current["instance"]
    before = Counter(w["app"] for w in saved["windows"])
    after = Counter(w["app"] for w in current["windows"])
    by_id = {w["id"]: w for w in current["windows"]}
    by_app = {w["app"]: w for w in current["windows"]}
    spaces = {s["id"] for s in current["spaces"]}
    name_counts = Counter(s["name"] for s in current["spaces"] if s["name"])
    # On a new Hyprland instance "1" means slot 1, not a user-named workspace.
    named = {s["name"]: s["id"] for s in current["spaces"] if name_counts[s["name"]] == 1
             and not (current.get("compositor") == "hyprland" and type(s["id"]) is int
                      and s["name"] == str(s["id"]))}
    for old in saved["windows"]:
        app = old["app"]
        if same:
            window = by_id.get(old["id"])
            if not window or window["app"] != app or window["pid"] != old["pid"]:
                continue
            if current.get("compositor") == "hyprland":
                if old.get("stable"):
                    if old["stable"] != window.get("stable"):
                        continue  # address reused, even by a window in the same process
                elif not old["pid"] or before[app] != 1 or after[app] != 1:
                    continue
        elif before[app] == after[app] == 1:
            window = by_app[app]
        else:
            continue
        dest = old["workspace"] if same and old["workspace"] in spaces else named.get(old["name"])
        if dest is not None and window["workspace"] != dest:
            yield window["id"], dest


def apply_move(current, wid, dest):
    # Revalidate against live data before EACH dispatch, including partial restores.
    # An address, class, output or name from an imported JSON is never a command.
    updated = snapshot()
    if (updated.get("compositor") != current.get("compositor") or updated["instance"] != current["instance"]
            or not any(w["id"] == wid and w in updated["windows"] for w in current["windows"])
            or not any(s["id"] == dest and s in updated["spaces"] for s in current["spaces"])):
        raise RuntimeError("session changed before window move")
    if current.get("compositor") == "hyprland":
        info = hypr_ipc.hypr_socket_path().lstat()
        if info.st_ino != current["instance"][1]:
            raise RuntimeError("compositor changed before window move")
        live = next(w for w in updated["windows"] if w["id"] == wid)
        hypr_ipc.move_window(wid, dest, expected=f"{info.st_dev}:{info.st_ino}", pid=live["pid"], stable_id=live.get("stable"))
    else:
        niri_request({"Action": {"MoveWindowToWorkspace": {
            "window_id": wid, "reference": {"Id": dest}, "focus": False}}}, expected=current["instance"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["save", "plan", "restore"])
    parser.add_argument("file", type=Path)
    args = parser.parse_args()
    current = snapshot()
    if args.action == "save":
        fd = os.open(args.file, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as out:
            json.dump(current, out)
        print(len(current["windows"]), "windows saved")
        return
    saved = normalize(json.loads(args.file.read_text()))
    moves = list(plan(saved, current))
    print(len(moves), "moves")
    for window, dest in moves:
        print("window", window, "-> workspace", dest)
        if args.action == "restore":
            apply_move(current, window, dest)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError, TypeError) as error:
        raise SystemExit(str(error)) from error
