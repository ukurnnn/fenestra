"""Keep machine-specific home directories out of tracked source, templates and docs."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
# A literal local account after a standard home root, not a variable/placeholder.
# A / precedes at least one path segment, or the bare home ends at a delimiter.
LOGIN_HOME = re.compile(rb"/(?:home|Users)/[A-Za-z0-9_][A-Za-z0-9_.-]*(?=/|[\s\"'`):;,]|$)")


class PortablePathsTests(unittest.TestCase):
    def test_examples(self):
        for root in (b"/" + b"home", b"/" + b"Users"):
            for fragment in (b"/example.user/.config/x", b"/example-user", b"/demo):"):
                with self.subTest(root=root, fragment=fragment):
                    self.assertRegex(root + fragment, LOGIN_HOME)
        for fragment in (b"$HOME/.config", b"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell",
                         b"~/project", b"/home/$USER", b"/" + b"home/<login>", b"/usr/share/wayland-sessions"):
            with self.subTest(fragment=fragment):
                self.assertNotRegex(fragment, LOGIN_HOME)

    @unittest.skipUnless((ROOT / ".git").exists() and shutil.which("git"), "requires a Git checkout")
    def test_tracked_files_do_not_embed_a_login_home(self):
        paths = subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).split(b"\0")
        found = []
        for raw in filter(None, paths):
            path = ROOT / os.fsdecode(raw)
            if path.is_symlink():
                # Check the symlink itself without following it outside this checkout.
                data = os.fsencode(os.readlink(path))
            elif path.is_file():
                with path.open("rb") as source:
                    head = source.read(8192)
                    if b"\0" in head:
                        continue
                    data = head + source.read()
            else:
                continue
            for n, line in enumerate(data.splitlines(), 1):
                if LOGIN_HOME.search(line):
                    found.append(f"{os.fsdecode(raw)}:{n}")
        self.assertFalse(found, "Use HOME, the XDG base directory, or Path.home():\n" + "\n".join(found))


if __name__ == "__main__":
    unittest.main()
