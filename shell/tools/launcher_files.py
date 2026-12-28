"""One bounded, name-only search within explicitly selected directories."""
import json
import os
import sys
import time


def directory(path):
    if not isinstance(path, str) or not path.startswith("/") or path.startswith("//") or "\0" in path:
        return False
    try:
        return path != "/" and os.path.realpath(path, strict=True) == path and os.path.isdir(path)
    except (OSError, ValueError):
        return False


def search(roots, query, budget=16000):
    if not query.strip() or not isinstance(roots, list):
        return []
    deadline = time.monotonic() + 0.6
    terms = query.casefold().split()[:12]
    matches = {}
    for root in roots[:16]:
        if not directory(root):
            continue
        pending = [root]
        while pending:
            path = pending.pop()
            if not directory(path):
                continue
            try:
                # Do not follow symlinks, including links inside selected roots.
                fd = os.open(path, os.O_DIRECTORY | os.O_NOFOLLOW)
                try:
                    if os.readlink(f"/proc/self/fd/{fd}") != path:
                        continue
                    with os.scandir(fd) as entries:
                        for item in entries:
                            budget -= 1
                            if budget < 0 or time.monotonic() > deadline:
                                return sorted(matches, key=matches.get)[:12]
                            if item.name.startswith(".") or item.is_symlink():
                                continue
                            name = os.path.join(path, item.name)
                            if item.is_dir(follow_symlinks=False):
                                pending.append(name)
                            elif item.is_file(follow_symlinks=False):
                                rel = name[len(root) + 1:].casefold()
                                if all(t in rel for t in terms):
                                    matches[name] = (not item.name.casefold().startswith(terms[0]), len(rel), rel)
                finally:
                    os.close(fd)
            except OSError:
                continue
    return sorted(matches, key=matches.get)[:12]


if __name__ == "__main__":
    if sys.argv[1] == "check":
        sys.exit(0 if directory(sys.argv[2]) else 1)
    print(json.dumps(search(sys.argv[3:], sys.argv[2])))
