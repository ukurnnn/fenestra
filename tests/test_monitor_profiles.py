"""Profile persistence, identity and compositor snapshot contracts."""
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest

SHELL = Path(__file__).resolve().parents[1] / "shell"


class ProfileResolution(unittest.TestCase):
    @unittest.skipUnless(shutil.which("node"), "requires Node to run the pure QML helper")
    def test_identity_validation_and_temporary_ownership(self):
        code = (SHELL / "MonitorProfiles.js").read_text()
        subprocess.run(["node", "-"], text=True, check=True, input=code + """
const assert = require("node:assert/strict")
const a = {name:"DP-1",model:"Studio 27",serialNumber:"x:y"}
const b = {name:"DP-2",model:"Studio 27",serialNumber:"002"}
const ka = "edid:Studio%2027:x%3Ay", kb = "edid:Studio%2027:002"
assert.deepEqual(ids([a,b], {}, {}), [ka,kb])
assert.deepEqual(ids([b,{...a,name:"HDMI-A-1"}], {}, {}), [kb,ka])
assert.deepEqual(ids([{name:"DP-3"}], {"DP-3":{model:b.model,serial:"002"}}, {}), [kb])
assert.deepEqual(ids([a,{...a,name:b.name}], {}, {}), ["port:DP-1","port:DP-2"])
assert.deepEqual(ids([a], {}, {"port:DP-1":{}}), ["port:DP-1"])
for (const serial of ["0x0000","unknown","0000","",null])
    assert.deepEqual(ids([{name:"eDP-1",serialNumber:serial}], {}, {}), ["port:eDP-1"])
const base = {enabled:true,position:"top"}
const profiles = {
    [ka]: {bar:{enabled:false}, dock:{enabled:true,position:"right"}},
    [kb]: {bar:{enabled:true,position:"left"}, dock:{enabled:true,position:"bottom"}}
}
const bytes = JSON.stringify(profiles)
assert.deepEqual(resolve(profiles,[ka],ka,ka,"bar",base), profiles[kb].bar)
assert.deepEqual(resolve(profiles,[ka],ka,ka,"dock",base), profiles[ka].dock)
assert.equal(resolve(profiles,[kb,ka],kb,ka,"bar",base).enabled,false)
assert.equal(resolve(profiles,[kb,ka],kb,kb,"bar",base).position,"left")
assert.equal(JSON.stringify(profiles),bytes)
assert.equal(resolve({[ka]:{bar:{enabled:false}}},[kb],kb,kb,"bar",base).enabled,false)
const raw = {constructor:{bar:base}, "port:B":{
    clock:{enabled:true,position:"bad",style:"minimal",x:-1,y:3,scale:12},
    bar:{compact:1,moduleOrder:{left:["x","x","bogus"],center:[],right:["y"]},
         hiddenModules:["bad","y","y"]},
    grid:{visible:false,size:7}, dock:{iconSize:100,pinnedApps:[" X ","x.desktop","/bad",null]}}}
const clean = sanitize(raw, ["x","y"])
assert.deepEqual(clean, {"port:B":{
    clock:{enabled:true,style:"minimal",x:0,y:1,scale:1.8},
    bar:{moduleOrder:{left:["x"],center:[],right:["y"]},hiddenModules:["y"]},
    grid:{visible:false}, dock:{iconSize:56,pinnedApps:["x.desktop"]}}})
assert.deepEqual(sanitize(clean,["x","y"]),clean)
""")

    def test_hyprland_monitor_metadata(self):
        snapshot = runpy.run_path(str(SHELL / "tools/hypr_ipc.py"))["snapshot"]
        monitors = [dict(name="DP-1", focused=True, model="Desktop", serial="X", scale=1),
                    dict(name="DP-2", focused=False, model="Portrait", serial="Y", scale=1.5)]
        state = snapshot(dict(monitors=monitors, workspaces=[], clients=[], activewindow={}, devices={}))
        self.assertEqual(state["output"], "DP-1")
        self.assertEqual(state["outputs"]["DP-2"], dict(model="Portrait", serial="Y", scale=1.5))

    @unittest.skipUnless(shutil.which("node"), "requires Node to compare the QML import schema")
    def test_backup_and_profile_validation(self):
        profile = runpy.run_path(str(SHELL / "tools/profile.py"))
        sb = profile["sb"]
        name = "monitor-layouts.json"
        saved = {"version": 1, "targetId": "edid:LCD:B", "profiles": {
            "port:A": {"clock": {"enabled": False}, "bar": {"enabled": True}},
            "edid:LCD:B": {
                "clock": {"enabled": True, "position": "custom", "scale": .85, "x": .31, "y": .44},
                "bar": {"enabled": True, "position": "right", "hiddenModules": ["clock", "bad", "clock"],
                        "moduleOrder": {"left": [], "center": ["clock"], "right": ["sysmon", "clock"]}},
                "island": {"position": "bottom", "enabled": True, "compact": True},
                "dock": {"iconSize": 80, "pinnedApps": ["Editor", "editor.desktop", "/bad"]},
                "stats": {"mode": "graph", "orientation": "column", "position": "invalid"},
                "grid": {"size": 48, "visible": True, "snap": 1},
                "extensions": {"position": "right", "enabled": False},
            },
            "constructor": {"clock": {"enabled": True}},
        }}
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            path = root / name
            path.write_text(json.dumps(saved))
            self.assertNotIn(name, sb.build_payload(root, SHELL, theme_only=True)["files"])
            profile["save"](root, SHELL, "dual")
            path.unlink()
            profile["apply"](root, SHELL, "dual")
            restored = json.loads(path.read_text())
            self.assertEqual(restored["targetId"], "edid:LCD:B")
            self.assertEqual(restored["profiles"]["edid:LCD:B"]["bar"]["moduleOrder"],
                             {"left": [], "center": ["clock"], "right": ["sysmon"]})
            code = (SHELL / "MonitorProfiles.js").read_text()
            args = json.dumps([saved["profiles"], sb.MODULES])
            result = subprocess.check_output(["node", "-"], text=True,
                input=code + f"\nconsole.log(JSON.stringify(sanitize(...{args})))")
            self.assertEqual(restored["profiles"], json.loads(result))
            backup = root / "future.json"
            backup.write_text(json.dumps({"app": "fenestra", "files": {name: dict(saved, version=2)}}))
            with self.assertRaises(SystemExit) as exc:
                sb.cmd_import(str(backup), root, SHELL)
            self.assertEqual(exc.exception.code, 4)
            self.assertEqual(json.loads(path.read_text()), restored)
            sb.cmd_reset(root, SHELL)
            self.assertEqual(json.loads(path.read_text()), {"version": 1, "profiles": {}, "targetId": ""})
