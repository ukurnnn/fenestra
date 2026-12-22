"""Load our opt-in shortcut module without a running compositor, then check its contracts."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "integrations/hyprland/fenestra.lua"
HARNESS = """
local started, startup = 0, nil
hl = {
    on = function(event, callback)
        assert(event == "hyprland.start" and startup == nil)
        startup = callback
    end,
    exec_cmd = function(command)
        assert(command == "qs")
        started = started + 1
    end,
    dsp = { exec_cmd = function(command) return command end },
    bind = function(key, command) print("bind", key, command) end,
    layer_rule = function(rule)
        assert(rule.no_anim == true)
        print("layer", rule.match.namespace)
    end,
}
dofile(arg[1])
assert(started == 0)  -- importing or reloading the configuration must not launch qs
startup()
assert(started == 1)
"""


class HyprlandConfigTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("lua"), "requires a Lua interpreter")
    def test_module_registers_real_shell_actions_and_only_matches_its_osd(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = subprocess.run([shutil.which("lua"), "-", str(MODULE)], input=HARNESS,
                                 env={"HOME": tmp, "PATH": os.defpath}, cwd=tmp,
                                 text=True, capture_output=True, timeout=5)
        self.assertEqual(run.returncode, 0, run.stderr)
        bindings, namespaces = {}, []
        for line in run.stdout.splitlines():
            kind, *args = line.split("\t")
            if kind == "layer":
                namespaces.append(args[0])
            else:
                self.assertEqual(kind, "bind")
                key, command = args
                self.assertNotIn(key, bindings)
                bindings[key] = command
        self.assertEqual(namespaces, ["^quickshell-osd$"])
        self.assertIn('WlrLayershell.namespace: "quickshell-osd"', (ROOT / "shell/Osd.qml").read_text())

        handlers = {}
        for path in (ROOT / "shell").glob("*.qml"):
            for block in re.split(r"\bIpcHandler\s*\{", path.read_text())[1:]:
                target = re.search(r'\btarget:\s*"([\w-]+)"', block)
                if target:
                    handlers[target[1]] = set(re.findall(r"\bfunction\s+(\w+)\(", block))

        self.assertGreaterEqual(len(bindings), 3)
        seen = set()
        for command in bindings.values():
            with self.subTest(command=command):
                prefix, ipc, call, target, action = command.split()
                self.assertEqual([prefix, ipc, call], ["qs", "ipc", "call"])
                self.assertIn(action, handlers[target])
                seen.add(target)
        self.assertTrue({"launcher", "controlcenter", "workspaceoverview"} <= seen)
