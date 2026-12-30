"""Hyprland socket1 commands and socket2 events, using only the Python stdlib.

The installed helper always targets this Wayland session. User-facing identifiers
are looked up again before dispatch; no shell, arbitrary dispatcher or startup
configuration is evaluated. Lua dispatcher expressions use fixed templates.
"""
import json
import os
from pathlib import Path
import re
import select
import socket
import stat
import sys
import time

QUERIES = {"monitors", "workspaces", "clients", "activewindow", "devices"}
SIGNATURE = re.compile(r"[A-Za-z0-9._-]+\Z")
ADDRESS = re.compile(r"0x[0-9a-fA-F]{1,16}\Z")
MAX_REPLY = 16 * 1024 * 1024


def selected_backend(env=None):
    """Match CompositorEnvironment.js. Don't target an inherited parent session."""
    env = os.environ if env is None else env
    desktop = {s.strip().lower() for s in env.get("XDG_CURRENT_DESKTOP", "").split(":") if s.strip()}
    sig = env.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    candidates = set()
    if os.path.isabs(env.get("NIRI_SOCKET", "")):
        candidates.add("niri")
    if os.path.isabs(env.get("XDG_RUNTIME_DIR", "")) and SIGNATURE.fullmatch(sig) and sig not in (".", ".."):
        candidates.add("hyprland")
    if desktop:
        hints = desktop & {"niri", "hyprland"}
        return next(iter(hints)) if len(hints) == 1 and hints <= candidates else "unknown"
    return next(iter(candidates)) if len(candidates) == 1 else "unknown"


def hypr_socket_path(env=None):
    env = os.environ if env is None else env
    if selected_backend(env) != "hyprland":
        raise RuntimeError("Not an unambiguous Hyprland session")
    return Path(env["XDG_RUNTIME_DIR"]) / "hypr" / env["HYPRLAND_INSTANCE_SIGNATURE"] / ".socket.sock"


def _identity(path):
    info = path.stat()
    if not stat.S_ISSOCK(info.st_mode):
        raise ValueError("Invalid compositor socket")
    return f"{info.st_dev}:{info.st_ino}"


def _request(command, env=None, expected=None):
    path = hypr_socket_path(env)
    if expected is not None and _identity(path) != expected:
        raise RuntimeError("The compositor instance changed")
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(3)
        sock.connect(str(path))
        if expected is not None and _identity(path) != expected:
            raise RuntimeError("The compositor instance changed")
        sock.sendall(command.encode("utf-8"))
        # Socket1 ends the reply by closing the connection, not with a newline.
        result = bytearray()
        while fragment := sock.recv(65536):
            result.extend(fragment)
            if len(result) > MAX_REPLY:
                raise ValueError("Compositor reply too large")
    return result.decode("utf-8").strip()


def query(command, env=None):
    if command not in QUERIES:
        raise ValueError("Unsupported compositor query")
    value = json.loads(_request("j/" + command, env))
    expected = dict if command in ("activewindow", "devices") else list
    if not isinstance(value, expected):
        raise ValueError("Invalid compositor response: " + command)
    return value


def workspace_ref(record):
    if not isinstance(record, dict):
        return None
    wid = record.get("id")
    if type(wid) is int and wid not in (0, -1):
        return wid
    # New socket1: numbered workspaces keep id; named workspaces have a
    # raw address (e.g. "Desk") plus type instead of a negative numeric id.
    key = record.get("address")
    if not isinstance(key, str) or not key:
        return None
    if record.get("type") == "normal" and key == record.get("name"):
        # A normal workspace can be *named* "special:notes" or "name:desk".
        # Its raw address must not be interpreted as a selector.
        return "name:" + key
    if record.get("type") == "special" and key.startswith("special:"):
        return key
    if not record.get("type") and (key.startswith(("name:", "special:")) or key == "special"):
        return key
    return None


def workspace_selector(record):
    wid = workspace_ref(record)
    if wid is None:
        raise ValueError("Invalid workspace")
    if isinstance(wid, int) and wid > 0:
        return str(wid)
    name = record.get("name")
    selector = (wid if isinstance(wid, str) else
                name if isinstance(name, str) and (name == "special" or name.startswith("special:")) else
                "name:" + name if isinstance(name, str) else "")
    if selector == "special":
        return selector
    if not selector.startswith(("name:", "special:")):
        raise ValueError("Unknown workspace selector")
    value = selector.split(":", 1)[1]
    # The legacy movetoworkspace dispatcher splits on comma. Only handle exact,
    # non-control names supported in both dispatch grammars; never guess.
    if not value or value != value.strip() or len(value) > 240 or any(c in value for c in ",;") or not value.isprintable():
        raise ValueError("Unsupported workspace selector")
    return selector


def _lua_string(value):
    # Fixed-width byte escapes are unambiguous in Lua for every UTF-8 byte.
    return '"' + "".join(chr(c) if 32 <= c < 127 and c not in (34, 92) else "\\%03d" % c
                         for c in value.encode("utf-8")) + '"'


def _dispatch(old, modern, env=None, expected=None):
    # Config dialect, not version, determines the grammar (0.55 supports both).
    # Probe using a side-effect-free, constant Lua statement. Never replay a
    # mutating command in another dialect after a timeout or ambiguous result.
    probe = _request("/eval return", env, expected)
    if probe == "ok":
        command = modern
    elif probe in ("unknown request", "eval is only supported with the lua config manager"):
        command = old
    else:
        raise RuntimeError("Unsupported Hyprland dispatcher dialect")
    if _request("/dispatch " + command, env, expected) != "ok":
        raise RuntimeError("Hyprland refused the action")


def _client(address, env, pid=None, stable_id=None):
    if not isinstance(address, str) or not ADDRESS.fullmatch(address) or int(address, 16) == 0:
        raise ValueError("Invalid window address")
    match = next((w for w in query("clients", env)
                  if isinstance(w, dict) and w.get("address") == address and w.get("mapped") is not False
                  and (pid is None or w.get("pid") == pid) and (not stable_id or w.get("stableId") == stable_id)), None)
    if match is None:
        raise ValueError("Window no longer exists")
    return match


def _space(ref, env):
    matches = [w for w in query("workspaces", env) if workspace_ref(w) == ref]
    if len(matches) != 1:
        raise ValueError("Workspace no longer exists")
    return matches[0]


def move_window(address, workspace_id, env=None, *, expected=None, pid=None, stable_id=None):
    expected = expected or _identity(hypr_socket_path(env))
    client = _client(address, env, pid, stable_id)
    dest = workspace_selector(_space(workspace_id, env))
    if workspace_ref(client.get("workspace")) == workspace_id:
        return
    window = "address:" + address
    _dispatch("movetoworkspacesilent " + dest + "," + window,
              "hl.dsp.window.move({workspace=" + _lua_string(dest) + ",window=" + _lua_string(window) + ",follow=false})",
              env, expected)


def _act(kind, payload, expected, env=None):
    if _identity(hypr_socket_path(env)) != expected:
        raise RuntimeError("The compositor instance changed")
    if kind == "window":
        addr, pid, *extra = payload
        if len(extra) > 1:
            raise ValueError("Invalid window payload")
        _client(addr, env, pid, *extra)
        window = "address:" + addr
        _dispatch("focuswindow " + window, "hl.dsp.focus({window=" + _lua_string(window) + "})", env, expected)
    elif kind == "workspace":
        record = _space(payload, env)
        dest = workspace_selector(record)
        if dest == "special" or dest.startswith("special:"):
            visible = next((m for m in query("monitors", env) if workspace_ref(m.get("specialWorkspace")) == payload), None)
            if visible:
                if visible.get("focused"):
                    return
                mon = visible["name"]
                if not isinstance(mon, str) or not re.fullmatch(r"[A-Za-z0-9_.-]+", mon):
                    raise ValueError("Unsupported output name")
                _dispatch("focusmonitor " + mon, "hl.dsp.focus({monitor=" + _lua_string(mon) + "})", env, expected)
            else:
                name = dest.partition(":")[2]
                _dispatch(("togglespecialworkspace " + name).rstrip(),
                          "hl.dsp.workspace.toggle_special(" + _lua_string(name) + ")", env, expected)
        else:
            _dispatch("workspace " + dest, "hl.dsp.focus({workspace=" + _lua_string(dest) + "})", env, expected)
    elif kind == "move":
        addr, pid, ref, *extra = payload
        if len(extra) > 1:
            raise ValueError("Invalid move payload")
        move_window(addr, ref, env, expected=expected, pid=pid, stable_id=extra[0] if extra else None)
    elif kind == "layout":
        keyboard, _ = _active_keymap(query("devices", env))
        if keyboard is None:
            raise RuntimeError("No usable keyboard layout")
        name = keyboard.get("name")
        if isinstance(name, str) and re.fullmatch(r"[a-zA-Z0-9_.-]+", name) and name not in ("main", "active", "current", "all"):
            target = name
        elif keyboard.get("main"):
            target = "current"
        else:
            raise RuntimeError("Cannot address fallback keyboard")
        if _request("/switchxkblayout " + target + " next", env, expected) != "ok":
            raise RuntimeError("Keyboard layout change failed")
    elif kind == "logout":
        _dispatch("exit", "hl.dsp.exit()", env, expected)
    else:
        raise ValueError("Unsupported action")


def _active_keymap(devices):
    # A virtual keyboard may temporarily be main but report the sentinel
    # "error" (seen with wtype). Prefer a usable main, then a usable fallback.
    fallback = (None, "")
    for keyboard in devices.get("keyboards") or []:
        if not isinstance(keyboard, dict):
            continue
        label = keyboard.get("active_keymap") or keyboard.get("activeKeymap")
        if not isinstance(label, str):
            continue
        label = label.strip()
        if label.casefold() in ("", "error", "[error]", "none"):
            continue
        if keyboard.get("main"):
            return keyboard, label
        if fallback[0] is None:
            fallback = keyboard, label
    return fallback


def snapshot(data):
    monitors, spaces = data["monitors"], data["workspaces"]
    active = {workspace_ref(m.get("activeWorkspace")) for m in monitors}
    active.update(workspace_ref(m.get("specialWorkspace")) for m in monitors)
    monitor = next((m for m in monitors if m.get("focused")), {})
    focused = workspace_ref(monitor.get("specialWorkspace")) or workspace_ref(monitor.get("activeWorkspace"))
    active_window = data["activewindow"].get("address")
    results = []
    for ws in spaces:
        ref = workspace_ref(ws)
        if ref is None:
            continue
        results.append(dict(ref=ref, name=ws.get("name") or "", output=ws.get("monitor") or "",
                            is_active=ref in active, is_focused=ref == focused))
    windows = []
    for w in data["clients"]:
        address = w.get("address", "")
        if not isinstance(address, str) or not ADDRESS.fullmatch(address) or int(address, 16) == 0 or w.get("mapped") is False:
            continue
        windows.append(dict(address=address, pid=w.get("pid"), stableId=w.get("stableId"), app_id=w.get("class") or w.get("initialClass") or "",
                            title=w.get("title") or "", workspace_ref=workspace_ref(w.get("workspace")),
                            is_focused=address == active_window))
    _, label = _active_keymap(data["devices"])
    if label.startswith("English"):
        label = "EN"
    elif label.startswith("Russian"):
        label = "RU"
    else:
        label = label[:3].upper() or "—"
    # Reuse the event-driven monitor snapshot for profile identity and DPI.
    outputs = {m["name"]: {k: m.get(k) for k in ("model", "serial", "scale")}
               for m in monitors if m.get("name")}
    return dict(spaces=results, windows=windows, output=monitor.get("name") or "", layout=label,
                outputs=outputs)


EVENTS = {
    # Query only affected domains and coalesce bursts; no idle polling.
    **dict.fromkeys(("workspace", "focusedmon", "focusedmonv2", "workspacev2", "activespecial", "activespecialv2",
                     "monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2", "moveworkspace",
                     "moveworkspacev2"), ("monitors", "workspaces", "clients", "activewindow")),
    **dict.fromkeys(("createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2",
                     "renameworkspace"), ("monitors", "workspaces", "clients")),
    **dict.fromkeys(("openwindow", "closewindow", "movewindow", "movewindowv2"), ("clients", "workspaces", "activewindow")),
    **dict.fromkeys(("activewindow", "activewindowv2"), ("activewindow",)),
    **dict.fromkeys(("windowtitle", "windowtitlev2"), ("clients", "activewindow")),
    **dict.fromkeys(("activelayout",), ("devices",)),
    "configreloaded": tuple(sorted(QUERIES)),
    "urgent": ("clients",),
}


def watch(env=None):
    path = hypr_socket_path(env)
    identity = _identity(path)
    with socket.socket(socket.AF_UNIX) as events:
        # Subscribe before taking the first snapshot: subsequent events repair
        # any changes occurring between the synchronous read-only queries.
        events.connect(str(path.with_name(".socket2.sock")))
        data = {}
        dirty = set(QUERIES)
        pending = bytearray()
        urgent = set()
        previous_view = None
        while True:
            if dirty:
                for key in sorted(dirty):
                    data[key] = query(key, env)
                view = snapshot(data)
                alive = {w["address"] for w in view["windows"] if not w["is_focused"]}
                urgent.intersection_update(alive)
                urgent_spaces = {w["workspace_ref"] for w in view["windows"] if w["address"] in urgent}
                for ws in view["spaces"]:
                    ws["is_urgent"] = ws["ref"] in urgent_spaces
                if _identity(path) != identity:
                    return
                # Hyprland can emit both legacy and v2 events for the same
                # state, even in different coalescing windows. Keep querying
                # authoritative domains, but don't publish identical views.
                if view != previous_view:
                    print(json.dumps({**view, "instance": identity}, separators=(",", ":")), flush=True)
                    previous_view = view
                dirty.clear()
            deadline = None
            while True:
                timeout = None if deadline is None else max(0, deadline - time.monotonic())
                if (deadline is not None and timeout == 0) or not select.select([events], [], [], timeout)[0]:
                    break
                chunk = events.recv(32768)
                if not chunk:
                    return
                pending.extend(chunk)
                lines = pending.split(b"\n")
                pending = lines.pop()
                if len(pending) > 65536:
                    raise ValueError("Invalid event line")
                for line in lines:
                    name, delim, payload = line.partition(b">>")
                    if delim:
                        event = name.decode("ascii", "ignore")
                        dirty.update(EVENTS.get(event, ()))
                        if event == "urgent":
                            address = payload.decode("ascii", "ignore").removeprefix("0x")
                            if re.fullmatch(r"[0-9a-fA-F]{1,16}", address):
                                urgent.add("0x" + address.lower())
                if dirty and deadline is None:
                    deadline = time.monotonic() + 0.035


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["watch"]:
            watch()
        elif len(sys.argv) == 4:
            _act(sys.argv[1], json.loads(sys.argv[3]), sys.argv[2])
        else:
            raise ValueError("Invalid compositor action")
    except (OSError, ValueError, RuntimeError, TypeError, KeyError) as error:
        print(str(error), file=sys.stderr)
        raise SystemExit(1)
