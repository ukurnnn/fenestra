"""Read cliphist previews, with private pins and optional observation dates."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

SECRET = re.compile(
    r"password|passwd|secret|token|api[_ -]?key|private key|bearer\s+|"
    r"otpauth://|\w+://[^/\s]+:[^/\s]+@|gh[pousr]_|github_pat_|"
    r"sk-[\w-]{12,}|AKIA[A-Z0-9]{16}|eyJ[\w-]+\.|^\s*\d{4,8}\s*$", re.I)


def entries(data):
    for line in data.split("\n"):
        ident, sep, preview = line.partition("\t")
        if sep and re.fullmatch("[0-9]+", ident) and preview:
            yield ident, preview


def fingerprint(ident, preview):
    # Avoid recording even a guessable digest of a short security code.
    if SECRET.search(preview):
        return "hidden-" + ident
    return hashlib.sha256(preview.encode()).hexdigest()


def save(path, pins):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as out:
        json.dump(sorted(pins) if isinstance(pins, set) else pins, out)
    os.replace(out.name, path)


def history(path, action="list", target=""):
    data = subprocess.run(["cliphist", "list"], stdout=subprocess.PIPE,
                          check=True).stdout.decode(errors="replace")
    rows = dict(entries(data))
    pins = set(json.loads(path.read_text())) if path.exists() else set()
    raw = os.getenv("FENESTRA_CLIPBOARD_DAYS", "")
    days = int(raw) if re.fullmatch("[1-9][0-9]{0,2}", raw) else 0
    dates = path.with_name("clipboard-seen.json")
    now = int(time.time())
    seen = {}
    if days:
        previous = json.loads(dates.read_text()) if dates.exists() else {}
        if not isinstance(previous, dict):
            raise ValueError("Invalid history dates")
        for key in rows:
            start = previous.get(key)
            seen[key] = start if type(start) is int and 0 < start <= now else now
    if action == "toggle":
        pins ^= {fingerprint(target, rows[target])}
    elif action == "wipe":
        subprocess.run(["cliphist", "wipe"], check=True)
        rows.clear()
    elif action in ("delete", "trim", "expire"):
        eligible = [key for key, text in rows.items() if fingerprint(key, text) not in pins]
        targets = [target] if action == "delete" else eligible[50:]
        if action == "expire":
            targets = [key for key in eligible if days and now - seen[key] >= days * 86400]
        for key in targets:
            if key in rows:
                subprocess.run(["cliphist", "delete"], input=(key + "\t\n").encode(), check=True)
                del rows[key]
    if action != "list":
        pins.intersection_update(fingerprint(k, v) for k, v in rows.items())
        save(path, pins)

    if days:
        save(dates, {key: seen[key] for key in rows})
    elif action == "wipe":
        dates.unlink(missing_ok=True)

    pinned, recent = [], []
    for key, text in rows.items():
        pin = fingerprint(key, text) in pins
        if not pin and len(recent) >= 100:
            continue
        hidden = bool(SECRET.search(text))
        (pinned if pin else recent).append(dict(
            id=key, text="" if hidden else text, hidden=hidden, pinned=pin))
    return pinned + recent


if __name__ == "__main__":
    state = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state")
    try:
        print(json.dumps(history(state / "quickshell/clipboard-pins.json", *sys.argv[1:])))
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError):
        print("null")
        sys.exit(1)
