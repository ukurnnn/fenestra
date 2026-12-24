"""Read-only syntax checks; all PAM service files here are synthetic."""
import importlib.util
import os
from pathlib import Path
import tempfile
import unittest

MODULE = Path(__file__).resolve().parents[1] / 'shell/tools/lock_pam.py'
spec = importlib.util.spec_from_file_location('lock_pam', MODULE)
lock_pam = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lock_pam)


class LockPamTests(unittest.TestCase):
    def test_plausible_forms(self):
        for contents in (
            b'#%PAM-1.0\nauth required pam_unix.so\naccount required pam_unix.so\n',
            b'auth include login\n',
            b'@include common-auth\n',
            b'-auth [success=2 default=ignore] pam_systemd_home.so\n'
            b'auth [success=1 \\\n default=bad] pam_unix.so try_first_pass\n',
        ):
            with self.subTest(contents=contents):
                self.assertEqual(lock_pam.syntax_state(contents), 'plausible')

    def test_malformed_shell_paste_is_not_a_valid_service(self):
        for contents in (
            b"sudo tee /etc/pam.d/quickshell > /dev/null << 'EOF'\n#%PAM-1.0\nauth required pam_unix.so\naccount required pam_unix.so\nEOF\n",
            b'auth required pam_unix.so\nEOF\n',
            b'```pam\nauth required pam_unix.so\n```\n',
            b'# empty\n', b'account required pam_unix.so\n', b'auth required\n',
            b'auth not-a-control pam_unix.so\n', b'auth [unclosed pam_unix.so\n',
            b'auth required pam_unix.so\x00\n', b'\xff', b'x' * (lock_pam.MAX_BYTES + 1),
        ):
            with self.subTest(contents=contents[:100]):
                self.assertEqual(lock_pam.syntax_state(contents), 'invalid')

    def test_explicit_config_directory_and_no_fifo_wait(self):
        with tempfile.TemporaryDirectory() as tmp:
            local, vendor = Path(tmp) / 'etc', Path(tmp) / 'usr'
            local.mkdir(); vendor.mkdir()
            self.assertEqual(lock_pam.service_state(local), 'missing')
            (vendor / 'quickshell').write_text('auth include login\n')
            self.assertEqual(lock_pam.service_state(local), 'missing')
            (local / 'quickshell').write_text('EOF\n')
            self.assertEqual(lock_pam.service_state(local), 'invalid')
            (local / 'quickshell').unlink()
            (local / 'quickshell').symlink_to(local / 'missing')
            self.assertEqual(lock_pam.service_state(local), 'unreadable')
            (local / 'quickshell').unlink()
            os.mkfifo(local / 'quickshell')
            self.assertEqual(lock_pam.service_state(local), 'unreadable')
            (local / 'quickshell').unlink()
            (local / 'quickshell').symlink_to(vendor / 'quickshell')
            self.assertEqual(lock_pam.service_state(local), 'plausible')
