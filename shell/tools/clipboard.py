"""Read cliphist previews, keeping only pin fingerprints in shell state."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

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
        json.dump(sorted(pins), out)
    os.replace(out.name, path)


def history(path, action="list", target=""):
    data = subprocess.run(["cliphist", "list"], stdout=subprocess.PIPE,
                          check=True).stdout.decode(errors="replace")
    rows = dict(entries(data))
    pins = set(json.loads(path.read_text())) if path.exists() else set()
    if action == "toggle":
        pins ^= {fingerprint(target, rows[target])}
    elif action == "wipe":
        subprocess.run(["cliphist", "wipe"], check=True)
        rows.clear()
    elif action in ("delete", "trim"):
        targets = [target] if action == "delete" else [
            key for key, text in rows.items() if fingerprint(key, text) not in pins
        ][50:]
        for key in targets:
            if key in rows:
                subprocess.run(["cliphist", "delete"], input=(key + "\t\n").encode(), check=True)
                del rows[key]
    if action != "list":
        pins.intersection_update(fingerprint(k, v) for k, v in rows.items())
        save(path, pins)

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
