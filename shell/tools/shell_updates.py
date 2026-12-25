"""Check the running Fenestra config against upstream master; never install an update."""
import argparse
import http.client
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import tempfile
import unicodedata
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


SHELL = Path(__file__).resolve().parents[1]
MARKER = ".fenestra-revision"
API = "https://api.github.com/repos/ukurnnn/fenestra"
LIMIT = 8
MAX_BYTES = 4 * 1024 * 1024
REVISION = re.compile(r"[0-9a-f]{40}")
RELEASE_TAG = re.compile(r"v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)")
RELEASE_BASE = "release-version.json"


def git(shell, *args):
    # Looking at a linked installation should not write its index or start a hook.
    return subprocess.check_output(
        ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", str(shell), *args],
        stderr=subprocess.DEVNULL, timeout=4, encoding="utf-8").strip()


def read_revision(shell):
    """Read an actual bounded revision stamp, never a link or named pipe."""
    try:
        fd = os.open(shell / MARKER, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as fp:
            if not stat.S_ISREG(os.fstat(fp.fileno()).st_mode):
                return ""
            raw = fp.read(129)
        if len(raw) > 128:
            return ""
        value = raw.strip().decode("ascii")
        return value if REVISION.fullmatch(value) else ""
    except (OSError, UnicodeError):
        return ""


def installed(shell):
    """Use only the directory of the loaded QML, never $PWD or an adjacent checkout."""
    shell = shell.resolve()
    # Handles archive/copy snapshots, including installations under a dotfiles repo.
    stamp = read_revision(shell)
    if shell.name == "shell" and (shell.parent / ".git").exists():
        try:
            # Recognize the source checkout, rather than a marker tracked by a dotfiles repo.
            if (Path(git(shell, "rev-parse", "--show-toplevel")).resolve() == shell.parent
                    and git(shell, "show", "HEAD:shell/.fenestra-revision") == "$Format:%H$"
                    and "shell/.fenestra-revision export-subst" in
                    git(shell, "show", "HEAD:.gitattributes").splitlines()):
                sha = git(shell, "rev-parse", "--verify", "HEAD")
                dirty = bool(git(shell, "status", "--porcelain", "--untracked-files=normal", "--", "."))
                if REVISION.fullmatch(sha):
                    return sha, dirty
        except (OSError, subprocess.SubprocessError, UnicodeError):
            pass
    return stamp, False


def stamp_copy(source, destination):
    """Expand a clean source revision only inside a copied configuration."""
    if source.resolve() == destination.resolve():
        raise ValueError("refusing to stamp the source directory")
    sha, dirty = installed(source)
    if dirty or not sha:
        # Never leave provenance from a copied stale/invalid stamp, including
        # a dereferenced symlink or an edited checkout.
        (destination / MARKER).unlink(missing_ok=True)
        return
    with tempfile.NamedTemporaryFile(dir=destination, mode="w", encoding="ascii", delete=False) as fp:
        fp.write(sha + "\n")
    try:
        os.replace(fp.name, destination / MARKER)
    finally:
        Path(fp.name).unlink(missing_ok=True)


class CheckError(Exception):
    """A UI-localizable failure, not a raw remote message."""


def fetch(path):
    req = Request(API + path, headers={"Accept": "application/vnd.github+json",
                                      "User-Agent": "Fenestra-update-check"})
    try:
        with urlopen(req, timeout=7) as response:
            data = response.read(MAX_BYTES + 1)
        if len(data) > MAX_BYTES:
            raise CheckError("size")
        return json.loads(data)
    except HTTPError as exc:
        if exc.code == 429 or (exc.code == 403 and (
                exc.headers.get("X-RateLimit-Remaining") == "0" or exc.headers.get("Retry-After")
                or b"rate limit" in exc.read(2048).lower())):
            raise CheckError("rate-limit") from exc
        if exc.code == 404 and path.startswith("/compare/"):
            raise CheckError("unrelated") from exc
        raise CheckError("github") from exc
    except (URLError, OSError, http.client.HTTPException) as exc:
        raise CheckError("network") from exc
    except (ValueError, UnicodeError) as exc:
        raise CheckError("response") from exc


def commit(row):
    if not isinstance(row, dict) or not isinstance(row.get("commit"), dict):
        raise CheckError("response")
    sha, message = row.get("sha"), row["commit"].get("message")
    if not isinstance(sha, str) or not REVISION.fullmatch(sha) or not isinstance(message, str):
        raise CheckError("response")
    # Only a one-line plain-text subject crosses the UI boundary (no markup or bidi controls).
    line = next(iter(message.splitlines()), "")
    subject = "".join(c for c in line if not unicodedata.category(c).startswith("C")).strip()[:180]
    return {"sha": sha, "subject": subject}


def check(shell, get=fetch):
    sha, dirty = installed(shell)
    result = {"installed": sha, "dirty": dirty, "remote": "", "tip": "", "status": "unknown",
              "count": 0, "commits": [], "error": ""}
    try:
        head = get("/commits?sha=master&per_page=1")
        if not isinstance(head, list) or not head:
            raise CheckError("response")
        tip = commit(head[0])
        result.update(remote=tip["sha"], tip=tip["subject"])
        if not sha:
            return result
        if sha == tip["sha"]:
            return dict(result, status="current")
        # Unpublished local commits may not exist at GitHub. If this checkout already
        # contains upstream's exact tip, recognize a local fast-forward without sending its SHA.
        directory = shell.resolve()
        if directory.name == "shell" and (directory.parent / ".git").exists():
            try:
                if (Path(git(directory, "rev-parse", "--show-toplevel")).resolve() == directory.parent
                        and git(directory, "rev-parse", "HEAD") == sha):
                    git(directory, "merge-base", "--is-ancestor", tip["sha"], sha)
                    return dict(result, status="ahead")
            except (OSError, UnicodeError, subprocess.SubprocessError):
                pass
        # Pin the upstream SHA from the first request. The branch may move between requests.
        value = get(f"/compare/{sha}...{tip['sha']}?per_page={LIMIT}")
        if not isinstance(value, dict):
            raise CheckError("response")
        status = {"ahead": "behind", "behind": "ahead", "diverged": "diverged"}.get(value.get("status"))
        n, local = value.get("ahead_by"), value.get("behind_by")
        if (type(n) is not int or type(local) is not int or min(n, local) < 0
                or not ((status == "behind" and n and not local) or (status == "ahead" and local and not n)
                        or (status == "diverged" and n and local))):
            raise CheckError("response")
        rows = value.get("commits")
        if not isinstance(rows, list) or len(rows) != min(n, LIMIT):
            raise CheckError("response")
        # The compare endpoint pages in oldest-first order; these are genuinely pending commits.
        return dict(result, status=status, count=n, commits=[commit(row) for row in rows])
    except CheckError as exc:
        code = str(exc)
        if code == "unrelated":
            return dict(result, status="unrelated")
        return dict(result, status="error", error=code)


def valid_release_tag(tag):
    return isinstance(tag, str) and len(tag) <= 32 and RELEASE_TAG.fullmatch(tag)


def bundled_release(shell):
    # A shipped base version is useful offline and for builds after a release.
    # It is not proof that the currently installed revision is the tag.
    try:
        with (shell / RELEASE_BASE).open("rb") as fp:
            data = json.loads(fp.read(1024))
        tag, sha = data.get("tag"), data.get("revision")
        if valid_release_tag(tag):
            # A release commit cannot contain its own hash. A tag-only file
            # supplies a base label, never an identity or an update target.
            if "revision" not in data:
                return tag, ""
            if isinstance(sha, str) and REVISION.fullmatch(sha):
                return tag, sha  # Legacy manifests with a known tag commit.
    except (OSError, UnicodeError, ValueError, AttributeError):
        pass
    return "", ""


def release_labels(result, shell, get=fetch):
    base_tag, base_sha = bundled_release(shell)
    tag, release_sha = base_tag, base_sha
    checked = False
    if result["remote"] and result["status"] != "error":
        try:
            latest = get("/releases/latest")
            candidate = latest.get("tag_name") if isinstance(latest, dict) else None
            if (not valid_release_tag(candidate) or latest.get("draft") is not False
                    or latest.get("prerelease") is not False):
                raise CheckError("response")
            # target_commitish can be a moving branch. Resolve the real tag to
            # its commit, including annotated tags, before claiming equality.
            tagged = commit(get("/commits/" + candidate))
            tag, release_sha = candidate, tagged["sha"]
            checked = True
        except CheckError:
            pass  # release metadata must never block the revision update check
    def exact(sha):
        if sha and sha == release_sha:
            return tag
        if sha and sha == base_sha:
            return base_tag
        return ""
    return dict(result, release_tag=tag, release_checked=checked,
                installed_release=exact(result["installed"]), installed_base=base_tag,
                remote_release=exact(result["remote"]))


def check_with_release(shell, get=fetch):
    return release_labels(check(shell, get), shell, get)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stamp-copy", type=Path, metavar="DEST",
                        help="record a known source revision in a copy; does not contact GitHub")
    args = parser.parse_args()
    if args.stamp_copy:
        stamp_copy(SHELL, args.stamp_copy)
        return
    # Bound total runtime as well as socket inactivity, including DNS and a slow trickle of bytes.
    def deadline(*_):
        raise CheckError("network")
    signal.signal(signal.SIGALRM, deadline)
    signal.alarm(27)
    try:
        print(json.dumps(check_with_release(SHELL)))
    finally:
        signal.alarm(0)


if __name__ == "__main__":
    main()
