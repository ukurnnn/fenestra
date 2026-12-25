"""Native installer staging and rollback, entirely in disposable HOME.

Mock toolchain commands here test only deployment behavior, not compilation.
The real pinned build and optical KDL validation run separately.
"""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "integrations/niri/session.sh"


def executable(path, source):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("#!/bin/sh\n" + source + "\n")
    path.chmod(0o700)
    return path


def mock_binary(path, marker=" [fenestra-liquid-glass-v2]", valid=True):
    return executable(path, f'''case "$1" in
--version) printf '%s\\n' 'niri fixture{marker}' ;;
validate) exit {0 if valid else 1} ;;
*) exit 12 ;;
esac''')


class NiriSessionInstallTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.app = self.home / ".local/lib/fenestra-niri"
        self.app.mkdir(parents=True)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        temp = self.home / "tmp"
        temp.mkdir()
        self.active = mock_binary(self.app / "niri", marker=" legacy")
        self.candidate = self.app / "niri-candidate"
        self.previous = self.app / "niri-previous"
        self.env = dict(os.environ, HOME=tmp.name, TMPDIR=str(temp),
                        XDG_CONFIG_HOME=str(self.home / "config"),
                        XDG_CACHE_HOME=str(self.home / "cache"),
                        PATH=str(self.bin) + os.pathsep + os.environ.get("PATH", os.defpath),
                        CARGO_BUILD_JOBS="2")
        for name in ("PKG_CONFIG_PATH", "SYSTEM_DEPS_LIBDISPLAY_INFO_LINK"):
            self.env.pop(name, None)
        self.legacy_bytes = self.active.read_bytes()

    def run_script(self, command, success=True):
        result = subprocess.run([str(SCRIPT), command], env=self.env,
                                capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result

    def toolchain(self, compatible=True, dynamic=False):
        binary = mock_binary(self.home / "compiled")
        self.env["MOCK_CANDIDATE"] = str(binary)
        self.env["MOCK_STATIC"] = "0" if compatible else "1"
        hwdata = self.home / "hwdata"
        hwdata.mkdir()
        (hwdata / "pnp.ids").write_text("ABC\tFixture\n")
        executable(self.bin / "pkg-config", '''case "$1" in
--variable=pkgdatadir) printf '%s\\n' "$HOME/hwdata"; exit 0 ;;
--exists) [ "$MOCK_STATIC" = 0 ] || [ "${SYSTEM_DEPS_LIBDISPLAY_INFO_LINK:-}" = static ]; exit $? ;;
*) exit 10 ;;
esac''')
        # The test isolates stage/promotion logic from networking and compilation.
        executable(self.bin / "curl", '''while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then shift; : > "$1"; exit 0; fi; shift
done; exit 1''')
        executable(self.bin / "sha256sum", "cat >/dev/null; exit 0")
        executable(self.bin / "tar", '''while [ "$#" -gt 0 ]; do
  if [ "$1" = -C ]; then shift; mkdir -p "$1/src" "$1/niri-config"; exit 0; fi; shift
done; exit 1''')
        executable(self.bin / "patch", "cat >/dev/null; exit 0")
        executable(self.bin / "meson", '''if [ "$1" = setup ]; then
  while [ "$#" -gt 0 ]; do
    if [ "$1" = --prefix ]; then shift; printf '%s\\n' "$1" > "$HOME/compat-prefix"; break; fi; shift
  done
elif [ "$1" = install ]; then
  prefix=$(cat "$HOME/compat-prefix")
  mkdir -p "$prefix/lib/pkgconfig"; : > "$prefix/lib/libdisplay-info.a"
fi''')
        executable(self.bin / "ninja", "exit 0")
        executable(self.bin / "readelf", 'echo "Shared library: [libdisplay-info.so.4]"' if dynamic else 'echo "Shared library: [libc.so.6]"')
        executable(self.bin / "cargo", '''[ "$*" = 'build --locked --release --bin niri' ] || exit 9
printf '%s|%s|%s\\n' "$CARGO_BUILD_JOBS" "${SYSTEM_DEPS_LIBDISPLAY_INFO_LINK:-}" "${PKG_CONFIG_PATH:-}" > "$HOME/cargo-log"
mkdir -p "$CARGO_TARGET_DIR/release"
cp "$MOCK_CANDIDATE" "$CARGO_TARGET_DIR/release/niri"; chmod 755 "$CARGO_TARGET_DIR/release/niri"''')
        return binary

    def test_build_only_stages_current_and_previous_are_untouched(self):
        binary = self.toolchain()
        backup = mock_binary(self.previous, marker=" older").read_bytes()
        self.run_script("build")
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.assertEqual(self.previous.read_bytes(), backup)
        self.assertEqual(self.candidate.read_bytes(), binary.read_bytes())
        self.assertEqual((self.home / "cargo-log").read_text().strip(), "2||")

    def test_explicit_promote_preserves_exact_previous_and_rollback(self):
        staged = mock_binary(self.candidate).read_bytes()
        self.run_script("promote")
        self.assertEqual(self.active.read_bytes(), staged)
        self.assertEqual(self.previous.read_bytes(), self.legacy_bytes)
        self.run_script("promote")
        self.assertEqual(self.previous.read_bytes(), self.legacy_bytes)
        self.run_script("rollback")
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.assertEqual(self.candidate.read_bytes(), staged)

    def test_invalid_candidate_or_symlink_never_replaces_active(self):
        mock_binary(self.candidate, marker=" legacy")
        self.run_script("promote", success=False)
        mock_binary(self.candidate, valid=False)
        self.run_script("promote", success=False)
        self.candidate.unlink()
        self.candidate.symlink_to(mock_binary(self.home / "outside"))
        self.run_script("promote", success=False)
        self.candidate.unlink()
        mock_binary(self.candidate)
        self.previous.symlink_to(self.home / "outside")
        self.run_script("promote", success=False)
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.assertTrue(self.previous.is_symlink())
        self.run_script("rollback", success=False)

    def test_arch_compatibility_is_private_static_and_candidate_only(self):
        binary = self.toolchain(compatible=False)
        self.run_script("build")
        jobs, link, prefix = (self.home / "cargo-log").read_text().strip().split("|")
        self.assertEqual((jobs, link), ("2", "static"))
        self.assertTrue(prefix.startswith(str(self.home / "tmp")))
        self.assertFalse(Path(prefix).exists(), "private build workspace should be cleaned")
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.assertEqual(self.candidate.read_bytes(), binary.read_bytes())

    def test_accidental_dynamic_compat_dependency_rejects_candidate(self):
        self.toolchain(compatible=False, dynamic=True)
        self.run_script("build", success=False)
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.assertFalse(self.candidate.exists())

    def test_enable_and_disable_do_not_promote_or_restart(self):
        mock_binary(self.candidate)
        executable(self.bin / "systemctl", '''printf '%s\\n' "$*" >> "$HOME/systemctl-log"
case "$*" in
  '--user show niri.service -p ExecStart --value') printf '%s\\n' '{ argv[]=/usr/bin/niri --session ; }' ;;
  '--user daemon-reload') exit 0;;
  *) exit 11;;
esac''')
        unit = self.home / "config/systemd/user/niri.service.d/90-fenestra-glass.conf"
        self.run_script("enable")
        self.assertTrue(unit.is_file())
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.run_script("disable")
        self.assertFalse(unit.exists())
        self.assertEqual(self.active.read_bytes(), self.legacy_bytes)
        self.assertEqual((self.home / "systemctl-log").read_text().splitlines(), [
            "--user show niri.service -p ExecStart --value", "--user daemon-reload", "--user daemon-reload"])
