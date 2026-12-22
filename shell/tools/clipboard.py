"""Opt-in cliphist ingestion, metadata-only listing, and on-demand previews.

Does not start a watcher, read the live selection or mirror cliphist payloads on disk.
"""
import base64
from collections import Counter
import fcntl
import hashlib
from io import BytesIO
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

# Heuristics, not a credential detector. Bound individual matches: the watcher
# may receive a whole document, not just cliphist's short single-line preview.
SECRET = re.compile(
    r"password|passwd|secret|token|пароль|токен|api[_ -]?key|private key|bearer\s+|"
    r"otpauth://|\b[a-z][a-z0-9+.-]{0,20}://[^/\s:@]{1,128}:[^/\s@]{1,256}@|"
    r"gh[pousr]_|github_pat_|sk-[\w-]{12,}|AKIA[A-Z0-9]{16}|eyJ[\w-]{2,256}\.|"
    r"^\s*\d{4,8}\s*$", re.I)
IMAGE = re.compile(
    r"^\[\[ binary data [^\]\n]{1,48}?\s+(png|jpe?g|gif|bmp|tiff?|webp)"
    r"(?:\s+(\d{1,8})x(\d{1,8}))?\s*\]\]$", re.I)
MAX_IMAGE = 8 * 1024 * 1024
MAX_TEXT = 1024 * 1024


def entries(data):
    for line in data.split("\n"):
        ident, sep, preview = line.partition("\t")
        if sep and re.fullmatch("[0-9]+", ident) and preview:
            yield ident, preview


def is_image(data):
    return (data.startswith((b"\x89PNG\r\n\x1a\n", b"\xff\xd8\xff", b"GIF87a", b"GIF89a",
                             b"BM", b"II*\0", b"MM\0*"))
            or (data.startswith(b"RIFF") and data[8:12] == b"WEBP"))


def collect(stream):
    # wl-paste supplies CLIPBOARD_STATE for each event. No bytes are needed to
    # honour a sensitive/clear/nil event. With older watchers, still filter text.
    if os.getenv("CLIPBOARD_STATE", "data") != "data":
        return False
    data = stream.read(MAX_IMAGE + 1)
    if not data or len(data) > MAX_IMAGE:
        return False
    # A printable string starting with e.g. "BM" must still pass the text
    # filter even though those bytes can also introduce a bitmap header.
    text = None
    if b"\0" not in data:
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            pass
    if text is not None:
        if len(data) > MAX_TEXT or not text.strip() or SECRET.search(text):
            return False
    elif not is_image(data):
        return False
    subprocess.run(["cliphist", "store"], input=data, check=True)
    return True


def fingerprint(ident, preview):
    # Historical v1 pins used the raw preview hash. Never persist a guessable
    # digest of a recognized code/password; those entries cannot be pinned.
    if SECRET.search(preview):
        return "hidden-" + ident
    return hashlib.sha256(preview.encode()).hexdigest()


def save(path, value):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as out:
        json.dump(sorted(value) if isinstance(value, set) else value, out)
    os.replace(out.name, path)


def listing():
    return dict(entries(subprocess.run(["cliphist", "list"], stdout=subprocess.PIPE,
                                       check=True).stdout.decode(errors="replace")))


def thumbnail(ident):
    # Listing never decodes images. Revalidate the ID and kind when the user
    # selects Preview, cap decoded input + pixels, and discard metadata.
    if not re.fullmatch("[0-9]+", ident) or not IMAGE.fullmatch(listing().get(ident, "")):
        return ""
    from PIL import Image, UnidentifiedImageError  # optional
    with subprocess.Popen(["cliphist", "decode", ident], stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL) as proc:
        blob = proc.stdout.read(MAX_IMAGE + 1)
        if len(blob) > MAX_IMAGE:
            proc.kill()
            return ""
        if proc.wait() or not is_image(blob):
            return ""
    try:
        with Image.open(BytesIO(blob), formats=("PNG", "JPEG", "GIF", "BMP", "TIFF", "WEBP")) as img:
            if img.width * img.height > 16_000_000:
                return ""
            img.thumbnail((192, 96))
            thumb = Image.new("RGBA", img.size)
            thumb.paste(img.convert("RGBA"))
            buf = BytesIO()
            thumb.save(buf, format="PNG")
            return "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode("ascii")
    except (OSError, ValueError, UnidentifiedImageError, Image.DecompressionBombError):
        return ""


def history(path, action="list", target=""):
    if action not in {"list", "toggle", "delete", "expire", "trim", "wipe", "forget-hidden"}:
        raise ValueError("Invalid history action")
    raw = os.getenv("FENESTRA_CLIPBOARD_DAYS", "")
    days = int(raw) if re.fullmatch("[1-9][0-9]{0,2}", raw) else 0
    if action == "list" and not days:
        return _history(path, action, target, days)
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    # Concurrent requests from the menu and launcher cannot clobber pins or dates.
    fd = os.open(path.with_name("clipboard.lock"), os.O_CREAT | os.O_RDWR, 0o600)
    with os.fdopen(fd, "r+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return _history(path, action, target, days)


def _history(path, action, target, days):
    rows = listing()
    stored = json.loads(path.read_text()) if path.exists() else []
    if not isinstance(stored, list) or not all(isinstance(s, str) for s in stored):
        raise ValueError("Invalid pin metadata")
    stored = set(stored)
    hashes = {k: fingerprint(k, v) for k, v in rows.items()}
    keys = {k: "v2:" + k + ":" + h for k, h in hashes.items()
            if not h.startswith("hidden-")}
    count = Counter(hashes.values())
    # Only migrate an old pin if its preview identifies exactly one entry.
    # An ambiguous legacy pin is not assigned to a possibly different record.
    pins = {v for k, v in keys.items() if v in stored or (hashes[k] in stored and count[hashes[k]] == 1)}
    dates = path.with_name("clipboard-seen.json")
    now = int(time.time())
    seen = {}
    if days:
        previous = json.loads(dates.read_text()) if dates.exists() else {}
        if not isinstance(previous, dict):
            raise ValueError("Invalid history dates")
        for key in rows:
            # Upgrade old ID-only dates by starting a fresh observation. A
            # recycled ID with a different preview must never expire on an old date.
            record = previous.get(key, {})
            since = record.get("at") if isinstance(record, dict) and record.get("key") == hashes[key] else None
            seen[key] = {"at": since if type(since) is int and 0 < since <= now else now,
                         "key": hashes[key]}
    if action == "toggle" and target in keys:
        pins ^= {keys[target]}
    elif action == "wipe":
        subprocess.run(["cliphist", "wipe"], check=True)
        rows.clear()
    elif action in ("delete", "trim", "expire", "forget-hidden"):
        eligible = [k for k in rows if keys.get(k) not in pins]
        targets = [target] if action == "delete" else eligible[50:]
        if action == "forget-hidden":
            targets = [k for k in rows if k not in keys]
        if action == "expire":
            # Never age-delete concealed data: content continuity cannot be
            # established safely if a database recycles the ID. Manual removal still works.
            targets = [k for k in eligible if days and k in keys and now - seen[k]["at"] >= days * 86400]
        for k in targets:
            if k in rows:
                subprocess.run(["cliphist", "delete"], input=(k + "\t\n").encode(), check=True)
                del rows[k]
    if action != "list":
        pins.intersection_update(keys[k] for k in rows if k in keys)
        save(path, pins)
    if action == "wipe":
        dates.unlink(missing_ok=True)
    elif days:
        save(dates, {k: seen[k] for k in rows})

    pinned, recent = [], []
    for key, text in rows.items():
        pin = keys.get(key) in pins
        if not pin and len(recent) >= 100:
            continue
        hidden = key not in keys
        image = IMAGE.fullmatch(text)
        kind = "image" if image else "binary" if text.startswith("[[ binary data") else "text"
        # Cliphist's binary description can be searched without revealing image contents.
        (pinned if pin else recent).append(dict(
            id=key, text="" if hidden else text, hidden=hidden, pinned=pin, kind=kind,
            format=image[1].upper() if image else "",
            dimensions=(image[2] + "×" + image[3]) if image and image[2] else ""))
    return pinned + recent


if __name__ == "__main__":
    state = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state")
    args = sys.argv[1:]
    try:
        if args == ["store"]:
            collect(sys.stdin.buffer)
        elif len(args) == 2 and args[0] == "thumbnail":
            print(json.dumps(thumbnail(args[1])))
        else:
            print(json.dumps(history(state / "quickshell/clipboard-pins.json", *args)))
    except (OSError, ImportError, ValueError, KeyError, subprocess.SubprocessError):
        if args != ["store"]:
            print("null")
        sys.exit(1)
