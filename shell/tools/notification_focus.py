"""Strict data-only focus rule schema for settings imports (matches NotificationFocus.js)."""
import re

KINDS = ("app", "workspace", "monitor", "bluetooth", "power")
ACTIONS = ("dnd", "private")
LIMIT = 32


def sanitize_rules(raw):
    out = []
    seen = set()
    if not isinstance(raw, list):
        return out
    for entry in raw:
        if not isinstance(entry, dict):
            continue
        kind, value, action, enabled = (entry.get(k) for k in ("kind", "value", "action", "enabled"))
        if (kind not in KINDS or action not in ACTIONS or not isinstance(enabled, bool)
                or not isinstance(value, str) or re.search(r"[\x00-\x1f\x7f]", value)):
            continue
        value = value.strip()
        if not value or len(value) > 128:
            continue
        if kind == "bluetooth":
            if not re.fullmatch(r"(?:[a-fA-F0-9]{2}:){5}[a-fA-F0-9]{2}", value):
                continue
            value = value.upper()
        key = (kind, value, action)
        if key not in seen:
            seen.add(key)
            out.append(dict(kind=kind, value=value, action=action, enabled=enabled))
            if len(out) == LIMIT:
                break
    return out
