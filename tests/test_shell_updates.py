"""Fenestra checks and provenance: no network or access to the user's package DB."""
import importlib.util
import io
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError, URLError

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("shell_updates", ROOT / "shell/tools/shell_updates.py")
updates = importlib.util.module_from_spec(spec)
spec.loader.exec_module(updates)
A, B = "a" * 40, "b" * 40


def row(sha, title="Example"):
    return {"sha": sha, "commit": {"message": title}}


class UpdateChecks(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.shell = Path(tmp.name) / "quickshell"
        self.shell.mkdir()
        (self.shell / updates.MARKER).write_text(A)
        self.calls = []

    def result(self, compare=None, head=B):
        def get(path):
            self.calls.append(path)
            if path == "/commits?sha=master&per_page=1":
                return [row(head, "Remote tip")]
            self.assertEqual(path, f"/compare/{A}...{head}?per_page={updates.LIMIT}")
            if isinstance(compare, Exception):
                raise compare
            return compare
        return updates.check(self.shell, get)

    def test_equal_uses_one_read(self):
        result = self.result(head=A)
        self.assertEqual((result["status"], result["count"], result["commits"]), ("current", 0, []))
        self.assertEqual(len(self.calls), 1)

    def test_missing_and_invalid_stamps_never_report_current_or_enter_a_url(self):
        for stamp in ("", "$Format:%H$", "../unexpected", "123", "a" * 41, A + " " * 100 + "x"):
            with self.subTest(stamp=stamp):
                (self.shell / updates.MARKER).write_text(stamp)
                self.calls.clear()
                result = self.result()
                self.assertEqual((result["status"], result["remote"], len(self.calls)), ("unknown", B, 1))

    def test_symlink_and_fifo_stamps_are_unknown_without_following_them(self):
        marker = self.shell / updates.MARKER
        external = self.shell.parent / 'external-revision'
        external.write_text(A)
        marker.unlink()
        marker.symlink_to(external)
        self.assertEqual(updates.installed(self.shell), ("", False))
        self.assertEqual(self.result(head=B)["status"], "unknown")
        marker.unlink()
        os.mkfifo(marker)
        self.calls.clear()
        self.assertEqual(updates.installed(self.shell), ("", False))
        self.assertEqual(self.result(head=B)["status"], "unknown")
        self.assertEqual(external.read_text(), A)

    def test_behind_page_is_capped_and_uses_actual_pending_commits(self):
        result = self.result({"status": "ahead", "ahead_by": 600, "behind_by": 0,
                              "commits": [row(f"{n:040x}", "<b>Subject\u202e</b>\n\nbody") for n in range(8)]})
        self.assertEqual((result["status"], result["count"], len(result["commits"])), ("behind", 600, 8))
        self.assertEqual(result["commits"][0]["subject"], "<b>Subject</b>")

    def test_ahead_and_diverged_not_counted_as_simple_updates(self):
        for remote, n, k, local in (("behind", 0, 3, "ahead"), ("diverged", 2, 4, "diverged")):
            with self.subTest(remote=remote):
                result = self.result({"status": remote, "ahead_by": n, "behind_by": k,
                                      "commits": [row(B)] * n})
                self.assertEqual(result["status"], local)

    def test_unknown_upstream_base_and_bad_response_are_distinct(self):
        self.assertEqual(self.result(updates.CheckError("unrelated"))["status"], "unrelated")
        for value in (None, {}, {"status": "ahead", "ahead_by": 1, "behind_by": 0, "commits": []}):
            self.assertEqual(self.result(value)["error"], "response")

    def test_network_rate_limit_and_api_errors(self):
        for error, code in ((URLError("offline"), "network"),
                            (HTTPError("", 403, "", {"X-RateLimit-Remaining": "0"}, io.BytesIO()), "rate-limit"),
                            (HTTPError("", 500, "", {}, io.BytesIO()), "github")):
            with self.subTest(code=code), patch.object(updates, "urlopen", side_effect=error):
                result = updates.check(self.shell)
                self.assertEqual((result["status"], result["error"], result["installed"]), ("error", code, A))


class ReleaseLabels(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.shell = Path(tmp.name)
        (self.shell / updates.RELEASE_BASE).write_text('{"tag":"v0.2.0","revision":"' + A + '"}')
        self.result = {"installed": A, "remote": B, "status":"behind", "count":1, "dirty":False}
        self.calls = []

    def get(self, path):
        self.calls.append(path)
        if path == "/releases/latest":
            return {"tag_name":"v0.3.0", "target_commitish":"master", "draft":False, "prerelease":False}
        self.assertEqual(path, "/commits/v0.3.0")
        return row(B)

    def test_exact_tag_is_resolved_and_revision_state_unchanged(self):
        result = updates.release_labels(self.result, self.shell, self.get)
        self.assertEqual(result["installed_release"], "v0.2.0")
        self.assertEqual(result["remote_release"], "v0.3.0")
        self.assertTrue(result["release_checked"])
        self.assertEqual(self.calls, ["/releases/latest", "/commits/v0.3.0"])
        self.assertEqual({k:result[k] for k in self.result}, self.result)

    def test_unreleased_build_uses_base_without_claiming_exact_release(self):
        result = updates.release_labels(dict(self.result, installed="c"*40, remote="d"*40), self.shell, self.get)
        self.assertEqual((result["installed_release"], result["remote_release"], result["installed_base"]), ("", "", "v0.2.0"))

    def test_release_failure_does_not_block_updates(self):
        def fail(_): raise updates.CheckError("network")
        result = updates.release_labels(self.result, self.shell, fail)
        self.assertEqual((result["status"], result["release_tag"], result["release_checked"], result["installed_release"]),
                         ("behind", "v0.2.0", False, "v0.2.0"))
        result = updates.release_labels(dict(self.result, status="error", remote=""), self.shell, self.get)
        self.assertEqual(self.calls, [])
        self.assertEqual(result["release_tag"], "v0.2.0")

    def test_tag_only_bundle_is_a_base_not_a_revision(self):
        (self.shell / updates.RELEASE_BASE).write_text('{"tag":"v0.3.0"}')
        (self.shell / updates.MARKER).write_text(B)

        def unavailable(path):
            raise updates.CheckError("network")

        def head_only(path):
            if path == "/commits?sha=master&per_page=1":
                return [row(B)]
            return unavailable(path)

        offline = updates.check_with_release(self.shell, unavailable)
        current = updates.check_with_release(self.shell, head_only)
        for result in (offline, current):
            self.assertEqual((result["installed_base"], result["installed_release"], result["remote_release"]),
                             ("v0.3.0", "", ""))
            self.assertFalse(result["release_checked"])
            self.assertEqual(result["count"], 0)
        self.assertEqual((offline["status"], current["status"]), ("error", "current"))
        # Only a resolved published tag can upgrade this label to an exact release.
        verified = updates.release_labels(current, self.shell, self.get)
        self.assertEqual((verified["installed_release"], verified["remote_release"], verified["status"]),
                         ("v0.3.0", "v0.3.0", "current"))

    def test_malformed_bundle_is_not_release_provenance(self):
        for content in ('{"tag":"not-a-version"}', '{"tag":"v0.3.0","revision":"bad"}'):
            with self.subTest(content=content):
                (self.shell / updates.RELEASE_BASE).write_text(content)
                self.assertEqual(updates.bundled_release(self.shell), ("", ""))

    def test_malformed_remote_tag_is_not_used_to_form_url(self):
        result = updates.release_labels(self.result, self.shell, lambda path: {"tag_name":"../../fake", "draft":False, "prerelease":False})
        self.assertEqual((result["release_tag"], result["release_checked"], result["status"]), ("v0.2.0", False, "behind"))


@unittest.skipUnless(shutil.which("git"), "requires git")
class InstallationIdentity(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo = self.root / "source"
        self.shell = self.repo / "shell"
        (self.shell / "tools").mkdir(parents=True)
        for name in (".gitattributes", ".gitignore", "install.sh", "shell/.fenestra-revision",
                     "shell/tools/shell_updates.py", "shell/tools/maintenance.py",
                     "shell/tools/installer.py", "shell/tools/in_shell_update.py",
                     "shell/tools/health.py", "shell/tools/hypr_ipc.py"):
            shutil.copyfile(ROOT / name, self.repo / name)
        for name in ("shell.qml", "BarConfig.qml"):
            (self.shell / name).write_text("// tracked\n")
        self.git("init", "-q")
        self.git("add", ".")
        self.git("commit", "-qm", "Base")
        self.sha = self.git("rev-parse", "HEAD")

    def git(self, *args):
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        return subprocess.check_output(["git", "-c", "user.name=test", "-c", "user.email=t@example.org",
                                        "-C", self.repo, *args], env=env, encoding="utf-8").strip()

    def install(self, dest, *args):
        subprocess.run(["bash", self.repo / "install.sh", "--copy", "--target", dest, *args],
                       stdout=subprocess.DEVNULL, check=True)

    def test_link_dirty_and_unrelated_checkout(self):
        link = self.root / "linked config"
        link.symlink_to(self.shell)
        (self.shell / "language.json").write_text("{}")
        self.assertEqual(updates.installed(link), (self.sha, False))
        (self.shell / "shell.qml").write_text("// changed")
        self.assertEqual(updates.installed(link), (self.sha, True))
        unrelated = self.repo / "quickshell"
        shutil.copytree(self.shell, unrelated)
        self.assertEqual(updates.installed(unrelated), ("", False))

    def test_clean_copy_survives_source_advancing_and_dirty_copy_is_unknown(self):
        dest = self.root / "a copied shell"
        self.install(dest, "--dry-run")
        self.assertFalse(dest.exists())
        self.install(dest)
        self.assertEqual(updates.installed(dest), (self.sha, False))
        (self.shell / "shell.qml").write_text("// newer")
        dirty = self.root / "dirty"
        (self.shell / updates.MARKER).write_text(B)
        self.install(dirty)
        self.assertEqual(updates.installed(dirty), ("", False))
        self.git("checkout", "--", "shell/.fenestra-revision")
        self.git("commit", "-qam", "Local change")
        result = updates.check(self.shell, lambda path: [row(self.sha)])
        self.assertEqual(result["status"], "ahead")
        self.assertEqual(updates.installed(dest), (self.sha, False))

    def test_maintenance_exchange_stamps_staged_revision(self):
        target = self.root / "config/quickshell"
        target.mkdir(parents=True)
        for name in ("shell.qml", "BarConfig.qml", "language.json"):
            (target / name).write_text("{}")
        # 'safe' and 'update' use the same stage(); this avoids requiring mv --exchange for a stamp test.
        args = ["python3", "-B", "-c",
                "import maintenance,sys; from pathlib import Path; "
                "maintenance.stage(Path(sys.argv[1]), Path(sys.argv[2]))", self.root / "next", target]
        subprocess.run(args, cwd=self.shell / "tools", check=True)
        self.assertEqual(updates.installed(self.root / "next"), (self.sha, False))
        self.assertEqual((self.root / "next/language.json").read_text(), "{}")

    def test_commit_archive_expands_marker_but_tree_archive_stays_unknown(self):
        for revision, prefix, expected in ((["HEAD", "shell"], "shell/", self.sha),
                                           (["HEAD:shell"], "", "$Format:%H$")):
            data = subprocess.check_output(["git", "-C", self.repo, "archive", *revision])
            with tarfile.open(fileobj=io.BytesIO(data)) as archive:
                self.assertEqual(archive.extractfile(prefix + updates.MARKER).read().decode().strip(), expected)
