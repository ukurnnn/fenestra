"""Black-box install.sh tests. All writes, tools, services and config are isolated."""
import errno
import fcntl
import hashlib
import json
import os
import pty
import re
import select
import shlex
import shutil
import struct
import subprocess as sp
import tempfile
import termios
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class InstallerTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.home = self.base / 'home'
        self.home.mkdir()
        self.target = self.home / 'config' / 'quickshell'
        self.bin = self.base / 'bin'
        self.bin.mkdir()
        # Copy the actual entry point and runtime, but never link to the real checkout.
        self.repo = self.base / 'checkout with spaces'
        self.repo.mkdir()
        shutil.copy2(ROOT / 'install.sh', self.repo)
        shutil.copytree(ROOT / 'shell', self.repo / 'shell', ignore=shutil.ignore_patterns('__pycache__'))
        # A local fixture must not observe another display's user processes.
        with (self.repo / 'shell/tools/health.py').open('a') as health:
            health.write('\nPROC = Path.home() / "empty-proc"\nPACMAN_DB = PROC\n')
        # Only allowlisted local utilities: no real package manager, network, sudo,
        # user credentials, compositor, system D-Bus or Quickshell entry point.
        for name in ('bash', 'sh', 'env', 'dirname', 'basename', 'realpath', 'readlink',
                     'cat', 'awk', 'sed', 'grep', 'date', 'mkdir', 'cp', 'mv', 'ln', 'rm',
                     'git', 'python3', 'tput', 'stty', 'mktemp', 'locale', 'id', 'tr', 'sort',
                     'cut', 'wc', 'head', 'uname', 'stat', 'chmod', 'rmdir'):
            path = shutil.which(name)
            if path:
                (self.bin / name).symlink_to(path)
        self.log = self.base / 'unexpected-commands'
        for name in ('sudo', 'systemctl', 'pkexec', 'pacman', 'yay', 'paru', 'qs', 'niri', 'hyprctl'):
            self.stub(name, 'printf "%s\\n" "$0 $*" >> "$CALL_LOG"; exit 97')
        self.env = dict(PATH=str(self.bin), HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / 'config'),
                        XDG_DATA_HOME=str(self.home / 'data'), XDG_STATE_HOME=str(self.home / 'state'),
                        XDG_CACHE_HOME=str(self.home / 'cache'), XDG_RUNTIME_DIR=str(self.home / 'runtime'),
                        CALL_LOG=str(self.log), GIT_CONFIG_NOSYSTEM='1', TERM='dumb', LC_ALL='C',
                        PYTHONDONTWRITEBYTECODE='1')

    def stub(self, name, body):
        path = self.bin / name
        path.unlink(missing_ok=True)
        path.write_text('#!/bin/sh\n' + body + '\n')
        path.chmod(0o755)

    def install(self, *args, succeeds=True, reply=''):
        result = sp.run([str(self.repo / 'install.sh'), *args], cwd=self.repo, env=self.env,
                        input=reply, capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        if succeeds:
            self.assertEqual(result.returncode, 0, output)
        else:
            self.assertNotEqual(result.returncode, 0, output)
        self.assertFalse(self.log.exists(), self.log.read_text() if self.log.exists() else '')
        return output

    def test_feature_check_is_read_only_and_distinguishes_optional(self):
        output = self.install('--plain', '--check')  # Optional tools deliberately absent
        self.assertIn('checkupdates', output)
        self.assertIn('matugen', output.lower())
        self.assertNotIn('\x1b', output)
        self.assertEqual(list(self.home.iterdir()), [])
        self.assertIn('No unambiguous supported session detected', output)
        (self.bin / 'qs').unlink()
        self.assertIn('missing qs', self.install('--plain', '--check', succeeds=False))
        self.assertEqual(list(self.home.iterdir()), [])

    def test_wallpaper_backend_is_manual_and_probe_is_read_only(self):
        output = self.install('--plain', '--print-deps')
        self.assertIn('awww|swww (manual setup;', output)
        warning = 'Wallpaper picker / live query (client only): missing awww|swww'
        self.assertIn(warning, self.install('--plain', '--check'))
        # An executable is not proof of a running daemon; checking must not run it.
        for backend in ('awww', 'swww'):
            with self.subTest(backend=backend):
                self.stub(backend, 'echo unexpected >> "$CALL_LOG"; exit 97')
                self.assertNotIn(warning, self.install('--plain', '--check'))
                (self.bin / backend).unlink()
                self.assertEqual(list(self.home.iterdir()), [])

    def test_check_uses_only_the_selected_session_and_never_opens_ipc(self):
        # Both CLIs are absent. Selection must agree with the shell, not PATH
        # and not a stale socket from a nested or previously running session.
        (self.bin / 'niri').unlink()
        (self.bin / 'hyprctl').unlink()
        niri = {'NIRI_SOCKET': str(self.base / 'not-a-socket')}
        hypr = {'HYPRLAND_INSTANCE_SIGNATURE': 'hypr-0123_4'}
        mixed = {**niri, **hypr}
        saved = self.env
        for marker, choice in [
            ({}, 'unknown'), (niri, 'niri'), (hypr, 'hyprland'), (mixed, 'unknown'),
            ({**mixed, 'XDG_CURRENT_DESKTOP': 'UWSM:HYPRLAND'}, 'hyprland'),
            ({**mixed, 'XDG_CURRENT_DESKTOP': 'niri'}, 'niri'),
            ({**mixed, 'XDG_CURRENT_DESKTOP': 'sway'}, 'unknown'),
            ({**mixed, 'XDG_CURRENT_DESKTOP': 'niri:Hyprland'}, 'unknown'),
            ({**niri, 'XDG_CURRENT_DESKTOP': 'Hyprland'}, 'unknown'),
            ({'HYPRLAND_INSTANCE_SIGNATURE': '../stale'}, 'unknown'),
        ]:
            with self.subTest(marker=marker):
                self.env = {**saved, **marker}
                output = self.install('--check', succeeds=choice != 'niri')
                self.assertEqual('Niri session (CLI for desktop actions)' in output, choice == 'niri')
                self.assertEqual('Hyprland session selected' in output, choice == 'hyprland')
                self.assertEqual('No unambiguous supported session detected' in output, choice == 'unknown')
                self.assertNotIn('missing hyprctl', output)
        self.env = saved
        self.assertEqual(list(self.home.iterdir()), [])
        self.assertFalse(list(self.repo.rglob('__pycache__')))

    def test_partial_install_does_not_report_a_missing_adapter_as_an_unknown_session(self):
        (self.repo / 'shell/tools/hypr_ipc.py').unlink()
        output = self.install('--check', succeeds=False)
        self.assertIn('Missing compositor adapter', output)
        self.assertNotIn('Traceback', output)
        self.assertNotIn('No unambiguous supported session detected', output)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_runtime_packages_are_in_printed_groups(self):
        output = self.install('--print-deps')
        core = next(line for line in output.splitlines() if line.startswith('[CORE]')).split()
        self.assertNotIn('niri', core)
        self.assertNotIn('hyprland', core)
        self.assertIn('[SESSION]', output)
        for package in ('quickshell', 'niri', 'hyprland', 'wireplumber', 'bluez-utils', 'pacman-contrib',
                        'ffmpeg', 'xdg-utils', 'cliphist', 'matugen', 'wf-recorder', 'wl-screenrec'):
            with self.subTest(package=package):
                self.assertIn(package, output)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_check_matches_actual_runtime_and_optional_inputs(self):
        # A long-name-only install cannot service the shell's internal qs calls.
        (self.bin / 'qs').rename(self.bin / 'quickshell')
        self.assertIn('Only the long quickshell command', self.install('--check', succeeds=False))
        (self.bin / 'quickshell').rename(self.bin / 'qs')
        (self.bin / 'sudo').unlink()
        for name in ('kitty', 'waypaper'):
            self.stub(name, 'echo unexpected >> "$CALL_LOG"; exit 97')
        out = self.install('--check')
        self.assertIn('No readable Waypaper config.ini', out)
        self.assertIn('missing sudo', out)
        self.assertIn('missing curl', out)
        self.assertIn('Session lock:', out)
        self.assertEqual(list(self.home.iterdir()), [])
        # The real backend reads saved config even without the GUI installed.
        conf = self.target.parent / 'waypaper/config.ini'
        conf.parent.mkdir(parents=True)
        conf.write_text('[Settings]\nwallpaper=/private/example.png\n')
        (self.bin / 'waypaper').unlink()
        out = self.install('--check')
        self.assertIn('config.ini is readable', out)
        self.assertNotIn('/private/', out)

    def test_unused_clis_and_greeter_are_not_dependencies_of_desktop_install(self):
        self.stub('pacman', 'case "$1" in -T) exit 1;; -Si|-Sp) exit 0;; *) exit 97;; esac')
        out = self.install('--deps', '--dry-run', '--no-aur')
        cmd, = [shlex.split(line.split('[dry]', 1)[1]) for line in out.splitlines() if '[dry]' in line]
        self.assertTrue({'qt6-5compat', 'playerctl', 'waypaper', 'greetd', 'awww', 'swww', 'matuwall'}.isdisjoint(cmd))
        self.assertIn('curl', cmd)
        self.assertIn('matugen', cmd)
        self.assertIn('[GREETER] greetd', self.install('--print-deps'))

    def test_existing_terminal_gets_a_selector_not_another_emulator(self):
        self.stub('pacman', 'case "$1" in -Si|-Sp) exit 0;; *) exit 97;; esac')
        for name in ('ghostty', 'thunar', 'swayimg'):
            self.stub(name, 'echo launched >> "$CALL_LOG"; exit 97')
        out = self.install('--apps', '--dry-run')
        self.assertIn('[dry] sudo pacman -S --needed xdg-terminal-exec', out)
        self.assertNotIn('--needed kitty', out)
        self.stub('xdg-terminal-exec', 'echo launched >> "$CALL_LOG"; exit 97')
        self.assertNotIn('[dry] sudo', self.install('--apps', '--dry-run'))

    def test_unavailable_sync_databases_are_not_treated_as_aur_packages(self):
        self.stub('pacman', 'case "$1" in -T) exit 1;; -Si) echo "repository unavailable" >&2; exit 1;; *) echo bad >> "$CALL_LOG"; exit 97;; esac')
        self.stub('yay', 'echo bad >> "$CALL_LOG"; exit 97')
        out = self.install('--deps', '--copy', '--yes', succeeds=False)
        self.assertIn('not falling back to the AUR', out)
        self.assertIn('repository unavailable', out)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_healthy_repo_queries_keep_real_aur_only_tools_separate(self):
        self.stub('pacman', 'case "$1" in -T) exit 1;; -Si) [ "$2" != headsetcontrol ];; -Sp) exit 0;; *) exit 97;; esac')
        self.stub('yay', 'echo bad >> "$CALL_LOG"; exit 97')
        out = self.install('--deps', '--dry-run', '--yes')
        commands = [shlex.split(line.split('[dry]', 1)[1]) for line in out.splitlines() if '[dry]' in line]
        aur, = [args for args in commands if args[0] == 'yay']
        self.assertEqual(aur, ['yay', '-S', '--needed', 'headsetcontrol'])
        repo, = [args for args in commands if 'pacman' in args]
        self.assertIn('qt6-base', repo)
        self.assertNotIn('headsetcontrol', repo)

    def test_batch_requires_an_action_and_rejects_bad_arguments(self):
        for args in ((), ('--yes',), ('--copy', '--link'), ('--copy', '--update'),
                     ('--target',), ('--aur-helper',), ('--not-an-option',)):
            with self.subTest(args=args):
                self.install(*args, succeeds=False)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_dry_runs_do_not_modify_the_destination(self):
        self.target.mkdir(parents=True)
        (self.target / 'shell.qml').write_text('previous')
        (self.target / 'BarConfig.qml').write_text('previous')
        expected = sorted(self.home.rglob('*'))
        for action in ('--copy', '--link', '--update'):
            with self.subTest(action=action):
                # Linking over an existing directory is now a blocking conflict.
                can_swap = '--exchange' in sp.check_output(['mv', '--help'], text=True)
                output = self.install(action, '--dry-run', '--yes', '--plain', succeeds=can_swap and action != '--link')
                if action == '--link':
                    self.assertIn('Conflict', output)
                elif not can_swap:
                    self.assertIn('Atomic exchange requires', output)
                self.assertEqual(sorted(self.home.rglob('*')), expected)
                self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')

    def test_copy_and_link_back_up_only_the_entry_not_its_referent(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest('GNU mv with atomic exchange unavailable')
        previous = self.base / 'separate checkout'
        previous.mkdir()
        file = previous / 'untouched'
        file.write_text('keep')
        for action in ('--copy', '--link'):
            with self.subTest(action=action):
                target = self.home / f'config {action[2:]}'
                target.symlink_to(previous, target_is_directory=True)
                self.install(action, '--yes', '--target', str(target))
                self.assertEqual(file.read_text(), 'keep')
                self.assertEqual([x.name for x in previous.iterdir()], ['untouched'])
                backups = list(self.home.glob(target.name + '.bak.*'))
                self.assertEqual(len(backups), 1)
                self.assertTrue(backups[0].is_symlink())
                self.assertEqual(backups[0].resolve(), previous)
                self.assertEqual(target.is_symlink(), action == '--link')
                if action == '--link':
                    self.assertEqual(target.resolve(), self.repo / 'shell')
                self.assertEqual((target / 'shell.qml').read_bytes(), (self.repo / 'shell/shell.qml').read_bytes())

    def test_never_installs_into_source_or_its_children(self):
        for action in ('--copy', '--link'):
            for target in (self.repo, self.repo / 'shell', self.repo / 'shell/nested/target'):
                with self.subTest(action=action, target=target.name):
                    self.install(action, '--target', str(target), '--yes', succeeds=False)
        self.assertFalse((self.repo / 'shell/nested').exists())
        self.assertTrue((self.repo / 'install.sh').is_file())

    def test_update_preserves_settings_and_recovers_previous_install(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest('GNU mv with atomic exchange unavailable')
        self.target.mkdir(parents=True)
        (self.target / 'shell.qml').write_text('previous')
        (self.target / 'BarConfig.qml').touch()
        (self.target / 'profiles').mkdir()
        (self.target / '.before-import-local').mkdir(mode=0o700)
        saved = {'profiles/work.json': b'{"version":1}\n', 'language.json': b'{"language":"ru"}\n',
                 '.before-import-local/language.json': b'{"language":"en"}\n',
                 '.last-wallpaper-path': b'/example/wallpaper.png\n'}
        for name, data in saved.items():
            (self.target / name).write_bytes(data)
        # The picker owns preferences outside the replaced shell directory.
        wallpaper_state = self.target.parent / 'fenestra/wallpaper-picker.json'
        wallpaper_state.parent.mkdir()
        wallpaper_bytes = b'{"directory":"/example/wallpapers","favorites":[]}\n'
        wallpaper_state.write_bytes(wallpaper_bytes)
        self.install('--update', '--yes')
        self.assertEqual(wallpaper_state.read_bytes(), wallpaper_bytes)
        self.assertEqual((self.target / 'shell.qml').read_bytes(), (self.repo / 'shell/shell.qml').read_bytes())
        slots = list(self.target.parent.glob('fenestra-recovery-*'))
        self.assertEqual(len(slots), 1)
        self.assertEqual((slots[0] / 'quickshell/shell.qml').read_text(), 'previous')
        for name, data in saved.items():
            self.assertEqual((self.target / name).read_bytes(), data, name)
        self.assertEqual((self.target / '.before-import-local').stat().st_mode & 0o777, 0o700)
        (self.target / 'language.json').write_bytes(b'{"language":"de"}\n')
        recovery = sp.run(['python3', '-B', str(self.repo / 'shell/tools/maintenance.py'),
                           'rollback', slots[0].name], env=self.env, capture_output=True, text=True)
        self.assertEqual(recovery.returncode, 0, recovery.stderr)
        self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')
        for name, data in saved.items():
            self.assertEqual((self.target / name).read_bytes(), data, name)
        self.assertEqual((slots[0] / 'quickshell/language.json').read_bytes(), b'{"language":"de"}\n')
        self.assertEqual(wallpaper_state.read_bytes(), wallpaper_bytes)

    def test_terminal_update_replaces_stale_gui_recovery_state(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest('GNU mv with atomic exchange unavailable')
        old, new = 'a' * 40, 'b' * 40
        self.target.mkdir(parents=True)
        (self.target / 'shell.qml').write_text('previous')
        (self.target / 'BarConfig.qml').touch()
        (self.target / '.fenestra-revision').write_text(old)
        (self.repo / 'shell/.fenestra-revision').write_text(new)
        (self.target / 'language.json').write_text('{"language":"ru"}')
        state = Path(self.env['XDG_STATE_HOME']) / 'fenestra/shell-update.json'
        state.parent.mkdir(parents=True)
        stale = {'phase': 'recovery-needed', 'operation': '1234567890123', 'error': 'restore',
                 'recovery': {'name':'fenestra-recovery-obsolete', 'from': 'c' * 40, 'to': old}}
        state.write_text(json.dumps(stale))
        # A failed exchange must not clear the GUI's recovery instructions.
        self.stub('mv', 'exit 42')
        self.install('--update', '--yes', succeeds=False)
        self.assertEqual(json.loads(state.read_text()), stale)
        (self.bin / 'mv').unlink()
        (self.bin / 'mv').symlink_to(shutil.which('mv'))
        self.install('--update', '--yes')
        result = json.loads(state.read_text())
        self.assertEqual((self.target / '.fenestra-revision').read_text().strip(), new)
        self.assertEqual((self.target / 'language.json').read_text(), '{"language":"ru"}')
        self.assertEqual((result['phase'], result['error'], result['operation']), ('idle', '', ''))
        recovery = result['recovery']
        self.assertEqual((recovery['from'], recovery['to']), (old, new))
        self.assertEqual((self.target.parent / recovery['name'] / 'quickshell/.fenestra-revision').read_text(), old)
        # Rollback through the actual terminal entry point also resets status.
        sp.run(['python3', '-B', str(self.repo / 'shell/tools/maintenance.py'),
                'rollback', recovery['name']], env=self.env, check=True, capture_output=True)
        self.assertEqual((self.target / '.fenestra-revision').read_text(), old)
        self.assertEqual((self.target / 'language.json').read_text(), '{"language":"ru"}')
        self.assertEqual(json.loads(state.read_text()), {'phase': 'idle', 'operation': '', 'error': ''})

    def test_terminal_update_refuses_busy_or_linked_lock(self):
        self.target.mkdir(parents=True)
        (self.target / 'shell.qml').write_text('previous')
        (self.target / 'BarConfig.qml').touch()
        lock = self.target.parent / '.fenestra-update.lock'
        with lock.open('w') as stream:
            fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertIn('Another Fenestra update is running', self.install('--update', '--yes', succeeds=False))
            self.assertEqual(list(self.target.parent.glob('fenestra-recovery-*')), [])
        lock.unlink()
        private = self.home / 'must-not-write'
        private.write_text('leave me alone')
        lock.symlink_to(private)
        self.install('--update', '--yes', succeeds=False)
        self.assertEqual(private.read_text(), 'leave me alone')
        self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')
        self.assertEqual(list(self.target.parent.glob('fenestra-recovery-*')), [])

    def test_update_retains_linked_settings_and_profiles(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest('GNU mv with atomic exchange unavailable')
        for linked in (False, True):
            with self.subTest(linked=linked):
                cfg = self.base / ('linked' if linked else 'copied') / 'config'
                cfg.mkdir(parents=True)
                target = cfg / 'quickshell'
                source = self.base / 'other checkout' / 'shell' if linked else target
                source.mkdir(parents=True)
                if linked:
                    target.symlink_to(os.path.relpath(source, cfg))
                source.chmod(0o700)
                (source / 'shell.qml').write_text('previous')
                (source / 'BarConfig.qml').touch()
                prefs = source.parent / 'my prefs'
                prefs.mkdir()
                (prefs / 'lang').write_text('{"language":"ru"}')
                (prefs / 'saved').mkdir()
                (prefs / 'saved/work.json').write_text('{"name":"work"}')
                (source / 'language.json').symlink_to('../my prefs/lang')
                (source / 'profiles').symlink_to('../my prefs/saved')
                (source / 'ui-style.json').symlink_to('language.json')
                if linked:
                    (source / 'my-style-data').write_text('custom')
                    (source / 'my-style.json').symlink_to('my-style-data')
                (source / '.last-wallpaper-path').symlink_to('../my prefs/wallpaper-later')
                self.env['XDG_CONFIG_HOME'] = str(cfg)
                self.install('--update', '--yes')
                self.assertFalse(target.is_symlink())
                self.assertEqual(target.stat().st_mode & 0o777, 0o700)
                for key in ('language.json', 'profiles', '.last-wallpaper-path'):
                    self.assertTrue((target / key).is_symlink(), key)
                self.assertEqual((target / 'language.json').read_text(), '{"language":"ru"}')
                self.assertEqual(os.readlink(target / 'ui-style.json'), 'language.json')
                if linked:
                    self.assertTrue((target / 'my-style.json').is_symlink())
                    self.assertEqual((target / 'my-style.json').read_text(), 'custom')
                self.assertEqual((target / 'profiles/work.json').read_text(), '{"name":"work"}')
                (prefs / 'wallpaper-later').write_text('/example/image.jpg')
                self.assertEqual((target / '.last-wallpaper-path').read_text(), '/example/image.jpg')
                slot, = cfg.glob('fenestra-recovery-*')
                sp.run(['python3', '-B', str(self.repo / 'shell/tools/maintenance.py'),
                        'rollback', slot.name], env=self.env, check=True, capture_output=True)
                self.assertEqual(target.is_symlink(), linked)
                self.assertEqual((target / 'shell.qml').read_text(), 'previous')
                self.assertEqual(os.readlink(target / 'language.json'), '../my prefs/lang')

    def menu(self, *args, columns=80, extra_env=None):
        master, slave = pty.openpty()
        self.addCleanup(os.close, master)
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 24, columns, 0, 0))
        try:
            process = sp.Popen([str(self.repo / 'install.sh'), *args], cwd=self.repo,
                               env={**self.env, 'TERM':'xterm-256color', 'LC_ALL':'C.UTF-8',
                                    'COLUMNS':str(columns), **(extra_env or {})},
                               stdin=slave, stdout=slave, stderr=slave)
        finally:
            os.close(slave)
        try:
            os.write(master, b'0\n')
            self.assertEqual(process.wait(timeout=5), 0)
        finally:
            if process.poll() is None:
                process.kill(); process.wait()
        output = b''
        while True:
            try:
                data = os.read(master, 8192)
            except OSError as exc:
                if exc.errno == errno.EIO:
                    break
                raise
            if not data:
                break
            output += data
        self.assertEqual(list(self.home.iterdir()), [])
        self.assertFalse(self.log.exists())
        return output.decode()

    def test_tty_menu_in_wide_utf8_terminal_can_exit_without_changes(self):
        menu = self.menu()
        self.assertRegex(menu, '[╭┌╔]')
        lines = re.sub(r'\x1b\[[0-9;]*m', '', menu).splitlines()
        frame = [line for line in lines if line.startswith(('╭','│','╰','┌','└','╔','║','╚'))]
        self.assertGreaterEqual(len(frame), 3)
        self.assertEqual(len({len(line) for line in frame}), 1, frame)

    def test_plain_narrow_and_no_color_terminal(self):
        plain = self.menu('--plain')
        self.assertIn('FENESTRA', plain.upper())
        self.assertNotIn('\x1b', plain)
        self.assertNotRegex(plain, '[╭┌╔]')
        self.assertNotRegex(self.menu(columns=38), '[╭┌╔]')
        self.assertNotIn('\x1b', self.menu(extra_env={'NO_COLOR':'1'}))

    def test_fresh_copy_installs_without_creating_a_backup(self):
        (self.repo / 'shell/language.json').write_text('{"language":"en"}')
        (self.repo / 'shell/.last-wallpaper-path').write_text('local-only')
        (self.repo / 'shell/bar-config.json.bak').write_text('previous settings from source')
        (self.repo / 'shell/.before-import-checkout').mkdir()
        self.install('--copy')
        self.assertFalse((self.target / '.before-import-checkout').exists())
        self.assertFalse((self.target / 'bar-config.json.bak').exists())
        self.assertFalse((self.target / 'language.json').exists())
        self.assertFalse((self.target / '.last-wallpaper-path').exists())
        self.assertTrue((self.target / 'shell.qml').is_file())
        self.assertFalse(self.target.is_symlink())
        self.assertFalse(list(self.target.parent.glob('*.bak.*')))
        self.assertTrue((self.target / 'tools/maintenance.py').is_file())

    def test_copy_does_not_inherit_a_linked_or_fifo_revision_stamp(self):
        marker = self.repo / 'shell/.fenestra-revision'
        external = self.base / 'source-revision'
        external.write_text('a' * 40)
        for kind in ('link', 'fifo'):
            with self.subTest(kind=kind):
                marker.unlink(missing_ok=True)
                if kind == 'link':
                    marker.symlink_to(external)
                else:
                    os.mkfifo(marker)
                target = self.home / kind
                self.install('--copy', '--target', str(target))
                self.assertFalse((target / '.fenestra-revision').exists())
                self.assertTrue((target / 'shell.qml').is_file())
        self.assertEqual(external.read_text(), 'a' * 40)

    def test_failed_stage_never_moves_the_previous_target(self):
        self.target.mkdir(parents=True)
        (self.target / 'shell.qml').write_text('previous')
        self.stub('python3', 'exit 42')
        self.install('--copy', '--yes', succeeds=False)
        self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')
        self.assertEqual(list(self.target.parent.iterdir()), [self.target])

    def test_failed_publication_restores_previous_target(self):
        self.install('--copy')
        (self.target / 'shell.qml').write_text('previous')
        self.stub('mv', 'if [ "$1" = --exchange ]; then exit 42; fi\nexec ' + shlex.quote(shutil.which('mv')) + ' "$@"')
        self.install('--update', '--yes', succeeds=False)
        self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')
        if '--exchange' in sp.check_output(['mv', '--help'], text=True):
            slot, = self.target.parent.glob('fenestra-recovery-*')
            self.assertTrue((slot / '.preparing').exists())
            self.assertIn('Incomplete staging', self.install('--rollback', slot.name, '--yes', succeeds=False))

    def test_release_041_reinstall_and_rollback(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest('GNU mv with atomic exchange unavailable')
        release = '34ac7080b6a07977a6caa22e909494273655114e'
        if sp.run(['git', 'cat-file', '-e', release], cwd=ROOT, env=self.env, capture_output=True).returncode:
            self.skipTest('v0.4.1 absent from shallow clone')
        archive = sp.check_output(['git', 'archive', release, 'shell'], cwd=ROOT, env=self.env)
        self.target.parent.mkdir(parents=True)
        sp.run([shutil.which('tar'), '-xf', '-'], cwd=self.target.parent, input=archive, env=self.env, check=True)
        (self.target.parent / 'shell').rename(self.target)
        self.assertEqual((self.target / '.fenestra-revision').read_text().strip(), release)
        old = (self.target / 'shell.qml').read_bytes()
        (self.target / 'language.json').write_text('{"language":"ru"}')
        (self.target / 'custom.qml').write_text('private')
        preview = self.install('--update', '--dry-run')
        slot = re.search(r'--rollback (fenestra-recovery-[\w-]+)', preview)[1]
        self.assertIn('Recovery only: custom.qml', preview)
        self.assertFalse((self.target.parent / slot).exists())
        self.install('--update', '--yes')
        self.assertNotEqual(old, (self.target / 'shell.qml').read_bytes())
        self.assertEqual((self.target / 'language.json').read_text(), '{"language":"ru"}')
        self.assertEqual((self.target.parent / slot / 'quickshell/custom.qml').read_text(), 'private')
        self.install('--copy', '--yes')
        self.assertEqual((self.target / 'language.json').read_text(), '{"language":"ru"}')
        self.install('--rollback', slot, '--yes')
        self.assertEqual((self.target / 'shell.qml').read_bytes(), old)
        self.assertEqual((self.target / 'custom.qml').read_text(), 'private')

    def test_failed_launch_restores_previous_tree_without_killing_a_session(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest('GNU mv with atomic exchange unavailable')
        self.install('--copy')
        (self.target / 'shell.qml').write_text('previous')
        self.stub('qs', 'case "$1" in list) echo "[]";; -p) exit 2;; *) echo bad >> "$CALL_LOG"; exit 97;; esac')
        result = self.install('--update', '--verify-launch', '--yes', succeeds=False)
        self.assertIn('Previous configuration restored', result)
        self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')
        self.stub('qs', 'case "$1" in list) echo \'[{"id":"live"}]\';; *) echo bad >> "$CALL_LOG"; exit 97;; esac')
        self.assertIn('is running', self.install('--update', '--verify-launch', '--yes', succeeds=False))
        self.assertEqual((self.target / 'shell.qml').read_text(), 'previous')

    def test_conflicts_and_corruption_stop_before_any_installation(self):
        self.target.mkdir(parents=True)
        (self.target / 'other.qml').write_text('theirs')
        self.assertIn('Conflict', self.install('--link', '--yes', succeeds=False))
        self.assertIn('Conflict', self.install('--copy', '--yes', succeeds=False))
        self.assertEqual((self.target / 'other.qml').read_text(), 'theirs')
        (self.target / 'shell.qml').write_text('previous')
        (self.target / 'BarConfig.qml').touch()
        (self.target / 'ui-style.json').write_text('{"broken":}')
        self.stub('pacman', 'case "$1" in -T) exit 1;; -Si|-Sp) exit 0;; *) echo bad >> "$CALL_LOG";; esac')
        out = self.install('--modules', 'network', '--update', '--yes', succeeds=False)
        if '--exchange' in sp.check_output(['mv', '--help'], text=True):
            self.assertIn('Invalid JSON', out)
        self.assertEqual((self.target / 'ui-style.json').read_text(), '{"broken":}')
        self.assertFalse(list(self.target.parent.glob('fenestra-recovery-*')))

    def private_greeter(self):
        src = self.repo / 'greeter'
        shutil.copytree(ROOT / 'greeter', src, symlinks=True)
        etc = self.base / 'etc'
        etc.mkdir()
        # Substitute constants in the private checkout only. Production accepts
        # neither an environment override for /etc nor a sudo test mode.
        worker = src / 'deployment.py'
        text = worker.read_text()
        self.assertIn('ETC = Path("/etc")', text)
        self.assertIn('ROOT = (0, 0)', text)
        worker.write_text(text.replace('ETC = Path("/etc")', f'ETC = Path({str(etc)!r})')
                          .replace('ROOT = (0, 0)', 'ROOT = (os.getuid(), os.getgid())'))
        return etc

    def test_reviewed_entry_point_migrates_greeter_and_existing_copy(self):
        if '--exchange' not in sp.check_output(['mv', '--help'], text=True):
            self.skipTest("GNU mv with atomic exchange unavailable")
        etc = self.private_greeter()
        src = self.repo / 'greeter'
        dst = etc / 'xdg/quickshell/greeter'
        dst.mkdir(parents=True)
        dst.chmod(0o755)
        rule = etc / 'polkit-1/rules.d/50-greeter.rules'
        rule.parent.mkdir(parents=True)
        for path in src.iterdir():
            if path.name in ('README.md', 'deploy.sh', 'deployment.py', '__pycache__'):
                continue
            live = rule if path.name == rule.name else dst / path.name
            live.write_bytes(path.read_bytes())
            live.chmod(0o755 if path.name == 'launch.sh' else 0o644)
        self.target.mkdir(parents=True)
        (self.target / 'shell.qml').write_text('previous')
        (self.target / 'BarConfig.qml').touch()
        (self.target / 'language.json').write_text('{"language":"ru"}')
        self.stub('greetd', 'exit 97')
        self.stub('getent', '[ "$2" = greeter ]')
        self.stub('sudo', """
[ "$1" = -- ] && [ "$2" = /usr/bin/python3 ] && [ "$3" = -I ] || exit 97
echo worker >> "$HOME/sudo.log"
shift 2
exec python3 "$@"
""")
        args = ('--greeter', '--copy', '--yes', '--plain', '--confirm-greeter')
        preview = self.install(*args, '--dry-run')
        self.assertIn('Greeter action: migrate Greeter 2.0 (root:root)', preview)
        self.assertIn('using --update', preview)
        self.assertFalse((self.home / 'sudo.log').exists())
        self.assertFalse((dst / '.fenestra-manifest.json').exists())
        self.env['FENESTRA_REVIEW_SHA'] = hashlib.sha256(preview.encode()).hexdigest()
        output = self.install(*args)
        self.assertEqual((self.home / 'sudo.log').read_text().splitlines(), ['worker'])
        self.assertIn('./greeter/deploy.sh --rollback backup-', output)
        manifest = json.loads((dst / '.fenestra-manifest.json').read_text())
        self.assertEqual(manifest['files'][rule.name], hashlib.sha256(rule.read_bytes()).hexdigest())
        self.assertEqual((self.target / 'language.json').read_text(), '{"language":"ru"}')
        previous, = self.target.parent.glob('fenestra-recovery-*/quickshell/shell.qml')
        self.assertEqual(previous.read_text(), 'previous')
        self.assertEqual((self.target / 'shell.qml').read_bytes(), (self.repo / 'shell/shell.qml').read_bytes())

    def test_separate_permissions_and_exclusive_integration_snippets(self):
        shutil.copytree(ROOT / 'integrations', self.repo / 'integrations')
        self.private_greeter()
        directory = self.target.parent / 'fenestra/integrations'
        for flag in ('--keybinds', '--integration', '--greeter'):
            out = self.install('--copy', '--compositor', 'niri', flag, '--yes', succeeds=False)
            self.assertTrue('Separate consent' in out or 'Conflict:' in out, out)
            self.assertEqual(list(self.home.iterdir()), [])
        for backend, ext, key, startup in (('niri', 'kdl', 'Mod+Space', 'spawn-at-startup'),
                                           ('hyprland', 'lua', 'SUPER + SPACE', 'hyprland.start')):
            opts = ('--compositor', backend, '--keybinds', '--integration', '--yes',
                    '--confirm-keybinds', '--confirm-integration')
            self.install(*opts, '--dry-run')
            keys = directory / f'{backend}-keys.{ext}'
            self.assertFalse(keys.exists())
            self.install(*opts)
            self.assertIn(key, keys.read_text())
            self.assertNotIn(startup, keys.read_text())
            self.assertIn(startup, (directory / f'{backend}-start.{ext}').read_text())
            keys.write_text('custom')
            self.assertIn('Conflict', self.install(*opts, succeeds=False))
            self.assertEqual(keys.read_text(), 'custom')
        self.assertFalse(self.target.exists())

    def test_only_selected_missing_packages_and_no_transaction_on_conflict(self):
        self.stub('pacman', 'case "$1" in -T) [ "$2" = bluez ];; -Si) exit 0;; -Sp) echo "bluez-utils 1.0";; *) echo bad >> "$CALL_LOG";; esac')
        out = self.install('--modules', 'bluetooth', '--dry-run')
        self.assertIn('bluez-utils 1.0', out)
        self.assertIn('present: bluez | missing: bluez-utils', out)
        self.assertEqual([s for s in out.splitlines() if s.startswith('[dry]')],
                         ['[dry] sudo pacman -S --needed bluez-utils'])
        self.stub('pacman', 'case "$1" in -T|-Sp) exit 1;; -Si) exit 0;; *) echo bad >> "$CALL_LOG";; esac')
        self.assertIn('Cannot preview', self.install('--copy', '--modules', 'network', '--yes', succeeds=False))
        self.assertFalse(self.target.exists())
        self.install('--modules', 'everything', succeeds=False)
        (self.bin / 'qs').unlink()
        self.assertIn('Missing: qs', self.install('--copy', '--dry-run'))

    def test_wizard_round_trip_and_review_cancellation(self):
        self.stub('pacman', 'case "$1" in -T) exit 0;; *) echo bad >> "$CALL_LOG";; esac')
        for decision in (b'q', b'a'):
            master, slave = pty.openpty()
            self.addCleanup(os.close, master)
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 30, 104, 0, 0))
            env = dict(self.env, LC_ALL='C.UTF-8', TERM='xterm-256color', NIRI_SOCKET='/fixture/niri')
            proc = sp.Popen([str(self.repo / 'install.sh')], env=env, cwd=self.repo,
                            stdin=slave, stdout=slave, stderr=slave)
            os.close(slave)
            try:
                # EN -> RU, copy, back from modules, copy, modules, integrations, review.
                os.write(master, b'\x1b[A\r\r\x1b[D\r\r\r' + ('вй' if decision == b'q' else 'вф').encode())
                data = bytearray()
                deadline = time.monotonic() + 15
                while time.monotonic() < deadline:
                    if select.select([master], [], [], .25)[0]:
                        try:
                            chunk = os.read(master, 16384)
                        except OSError as exc:
                            if exc.errno == errno.EIO:
                                break
                            raise
                        if not chunk:
                            break
                        data.extend(chunk)
                self.assertEqual(proc.wait(timeout=2), 0, data[-700:])
                output = data.decode()
                self.assertIn('План изменений', output)
                self.assertIn('Manifest:', output)
                self.assertIn('\x1b[?25h', output)
                self.assertEqual(self.target.is_dir(), decision == b'a')
                self.assertFalse(self.log.exists())
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
        command = self.home / '.local/bin/fenestra'
        self.assertTrue(command.is_symlink())
        result = sp.run([command, 'doctor', '--json'], env=self.env, text=True, capture_output=True)
        self.assertEqual(json.loads(result.stdout)['install'], 'directory')

    def test_changed_release_after_review_cannot_apply(self):
        opts = ('--copy', '--plain', '--yes')
        preview = self.install(*opts, '--dry-run')
        self.env['FENESTRA_REVIEW_SHA'] = hashlib.sha256(preview.encode()).hexdigest()
        (self.repo / 'shell/shell.qml').write_text('changed')
        self.assertIn('Plan changed', self.install(*opts, succeeds=False))
        self.assertEqual(list(self.home.iterdir()), [])

    def test_dry_run_dependency_resolution_never_installs_or_replaces_installed_alternative(self):
        # Only metadata queries are allowed. The installed alternative should be
        # recognized before its repository equivalent is considered for install.
        self.stub('pacman', 'case "$1" in -T) [ "$2" = quickshell-git ];; -Si|-Sp) exit 0;; *) printf "%s" "$*" >> "$CALL_LOG"; exit 97;; esac')
        output = self.install('--deps', '--dry-run', '--yes', '--no-aur')
        planned = [shlex.split(line.split('[dry]', 1)[1]) for line in output.splitlines() if '[dry]' in line]
        package_command, = [cmd for cmd in planned if 'pacman' in cmd and '-S' in cmd]
        for name in ('pacman-contrib', 'bluez', 'bluez-utils', 'pciutils', 'pipewire-audio', 'python-gobject'):
            self.assertIn(name, package_command)
        self.assertTrue({'kitty', 'thunar', 'swayimg'}.isdisjoint(package_command))
        self.assertNotIn('--noconfirm', package_command)
        self.assertNotIn('quickshell', package_command)
        self.assertNotIn('quickshell-git', package_command)
        self.assertNotIn('niri', package_command)
        self.assertNotIn('hyprland', package_command)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_preserve_existing_pulse_server_and_pipewire_session_manager(self):
        for installed in ('pulse-native-provider', 'pipewire-session-manager'):
            with self.subTest(installed=installed):
                self.stub('pacman', f'case "$1" in -T) [ "$2" = {installed} ] || [ "$2" = power-profiles-daemon ];; -Si|-Sp) exit 0;; *) exit 97;; esac')
                out = self.install('--all', '--dry-run', '--yes', '--no-aur')
                args, = [shlex.split(s.split('[dry]', 1)[1]) for s in out.splitlines()
                         if '[dry]' in s and 'pacman -S' in s]
                self.assertNotIn('power-profiles-daemon', args)  # satisfied by virtual provider
                self.assertNotIn('wireplumber', args)  # would replace a selected provider
                self.assertTrue({'kitty', 'thunar', 'swayimg'}.isdisjoint(args))
                if installed == 'pulse-native-provider':
                    self.assertNotIn('pipewire-pulse', args)
                    self.assertNotIn('pipewire-audio', args)
                    self.assertIn('Existing PulseAudio-compatible server kept', out)

    def test_starter_apps_plan_respects_other_apps_and_desktop_handlers(self):
        self.stub('pacman', 'case "$1" in -Si|-Sp) exit 0;; *) printf "%s" "$*" >> "$CALL_LOG"; exit 97;; esac')
        self.stub('imv', 'echo renameutils >> "$CALL_LOG"; exit 97')  # ambiguous: interactive move, not always an image viewer
        out = self.install('--apps', '--dry-run')
        self.assertIn('sudo pacman -S --needed kitty thunar swayimg', out)
        # Existence only: the installer must not launch these or change MIME defaults.
        self.stub('foot', 'echo launched >> "$CALL_LOG"; exit 97')
        self.stub('xdg-mime', 'case "$1 $2 $3" in "query default image/png") echo org.example.Viewer.desktop;; "query default inode/directory") :;; *) echo changed >> "$CALL_LOG"; exit 97;; esac')
        out = self.install('--apps', '--dry-run')
        self.assertIn('sudo pacman -S --needed thunar', out)
        self.assertNotIn('sudo pacman -S --needed kitty', out)
        self.assertNotIn('thunar swayimg', out)
        self.stub('dolphin', 'echo launched >> "$CALL_LOG"; exit 97')
        out = self.install('--apps', '--dry-run')
        self.assertIn('already covered', out)
        self.assertNotIn('sudo pacman', out)
        self.assertEqual(list(self.home.iterdir()), [])



if __name__ == '__main__':
    unittest.main()
