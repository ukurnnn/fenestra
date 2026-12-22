"""Bounded local store for Fenestra's declarative presentation scenarios.

No rule text is evaluated or used as a path or process name. Fixed file and
schema only. The runner is QML; this helper does not observe activity.
"""
import contextlib
import fcntl
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile


LIMIT = 16
MAX_BYTES = 48 * 1024
TRIGGERS = ("app", "workspace", "monitor", "time")
ACTIONS = ("classic", "material", "glass", "reduce-motion", "dnd")
CLOCK = r"(?:[01][0-9]|2[0-3]):[0-5][0-9]"
DEFAULT = {"version": 1, "enabled": False, "rules": []}


def valid(data):
    if (not isinstance(data, dict) or set(data) != {"version", "enabled", "rules"}
            or type(data["version"]) is not int or data["version"] != 1
            or type(data["enabled"]) is not bool or not isinstance(data["rules"], list)
            or len(data["rules"]) > LIMIT):
        return False
    ids, seen = set(), set()
    for row in data["rules"]:
        if not isinstance(row, dict) or set(row) != {"id", "enabled", "trigger", "value", "action"}:
            return False
        key, trigger, value, action = (row[k] for k in ("id", "trigger", "value", "action"))
        if (not isinstance(key, str) or not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,47}", key)
                or key in ids or type(row["enabled"]) is not bool
                or trigger not in TRIGGERS or action not in ACTIONS
                or not isinstance(value, str) or not 1 <= len(value.encode("utf-16-le", "surrogatepass")) // 2 <= 128
                or value.strip() != value or re.search(r"[\x00-\x1f\x7f-\x9f\ud800-\udfff]", value)):
            return False
        if trigger == "time" and (not re.fullmatch(f"{CLOCK}-{CLOCK}", value) or value[:5] == value[6:]):
            return False
        signature = (trigger, value, action)
        if signature in seen:
            return False
        ids.add(key)
        seen.add(signature)
    return True


def read(root):
    try:
        # Never follow an individual settings-file link, device or blocking FIFO.
        fd = os.open(root / "automation.json", os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    except FileNotFoundError:
        return DEFAULT
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise ValueError("invalid")
        raw = stream.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise ValueError("invalid")
    data = json.loads(raw.decode("utf-8"))
    if not valid(data):
        raise ValueError("invalid")
    return data


def write(root, expected, updated):
    if not valid(expected) or not valid(updated):
        return "invalid"
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    fd = os.open(root / ".settings.lock", os.O_RDWR | os.O_CREAT | os.O_NONBLOCK | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "r+b") as lock:
        if not stat.S_ISREG(os.fstat(lock.fileno()).st_mode):
            return "invalid"
        # Another settings writer may be importing. Do not stall the editor.
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return "busy"
        if read(root) != expected:
            return "stale"
        tmp = None
        try:
            with tempfile.NamedTemporaryFile(dir=root, mode="w", encoding="utf-8",
                                             delete=False, prefix=".scenarios-") as stream:
                tmp = stream.name
                json.dump(updated, stream, ensure_ascii=False, indent=2)
                stream.write("\n")
                stream.flush()
                os.fsync(stream.fileno())
            os.replace(tmp, root / "automation.json")
        finally:
            if tmp is not None:
                with contextlib.suppress(FileNotFoundError):
                    os.unlink(tmp)
    return ""


def main(args):
    root = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "quickshell"
    try:
        if args == ["read"]:
            return {"config": read(root)}
        if len(args) == 3 and args[0] == "write":
            new = json.loads(args[2])
            error = write(root, json.loads(args[1]), new)
            return {"error": error} if error else {"config": new}
    except (ValueError, RecursionError, UnicodeError):
        return {"error": "invalid"}
    except OSError:
        return {"error": "io"}
    return {"error": "request"}


if __name__ == "__main__":
    print(json.dumps(main(sys.argv[1:]), ensure_ascii=True, separators=(",", ":")))
