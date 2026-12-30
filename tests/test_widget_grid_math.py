"""Pure geometry: nearest valid snap targets and exact guide cutouts. No desktop required."""
from pathlib import Path
import shutil
import subprocess
import unittest


@unittest.skipUnless(shutil.which("node"), "needs a JavaScript runtime")
class WidgetGridMath(unittest.TestCase):
    def test_logical_snapping_and_plate_cutouts(self):
        module = Path(__file__).resolve().parents[1] / "shell/widgets/WidgetGeometry.js"
        assertions = """
const assert = require("node:assert/strict")
for (const lo of [0, 12, 88]) for (const step of [16, 24, 32, 48, 64]) {
    for (const width of [-1, 0, 1, step - 1, step, step + 3, 184.5]) {
        const hi = lo + Math.max(0, width)
        const valid = [lo, hi]
        for (let x = lo + step; x < hi; x += step) valid.push(x)
        for (let raw = lo - 2; raw <= hi + 3; raw += .25) {
            assert.equal(snapAxis(raw, lo, lo + width, step, false), Math.min(hi, Math.max(lo, raw)))
            const result = snapAxis(raw, lo, lo + width, step, true)
            assert(valid.includes(result))
            assert.equal(Math.abs(raw - result), Math.min(...valid.map(x => Math.abs(x - raw))))
        }
    }
}
const area = {x: 12, y: 29, width: 43, height: 41}
const boxes = [
    {x:0, y:0, width:0, height:0}, // hidden
    {x:18.4, y:35.2, width:11.2, height:9.5}, // fractional drag
    {x:20, y:35, width:30, height:22}, // overlapping or touching the first
    {x:0, y:0, width:24, height:81}, // clipped by multiple edges
    {x:73, y:24, width:42, height:55}, // off this output
    {x:0, y:0, width:102, height:101} // covers the whole available area
]
for (const a of boxes) for (const b of boxes) {
    const strips = guideRegions(area, a, b)
    assert(strips.length <= 15)
    for (const r of strips) {
        assert(r.x >= 0 && r.y >= 0 && r.w > 0 && r.h > 0)
        assert(r.x + r.w <= area.width && r.y + r.h <= area.height)
    }
    for (let y = 0; y < area.height; y++) for (let x = 0; x < area.width; x++) {
        const expected = ![a,b].some(r => r.width > 0 && r.height > 0
            && x + area.x >= Math.floor(r.x) - 1 && x + area.x < Math.ceil(r.x + r.width) + 1
            && y + area.y >= Math.floor(r.y) - 1 && y + area.y < Math.ceil(r.y + r.height) + 1)
        const covering = strips.filter(r => x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h)
        assert.equal(covering.length, Number(expected))
    }
}
assert.deepEqual(guideRegions({x:0,y:0,width:0,height:10}, boxes[1], boxes[2]), [])
"""
        result = subprocess.run(["node", "-e", module.read_text() + assertions],
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_per_output_panel_insets_and_fit(self):
        module = Path(__file__).resolve().parents[1] / "shell/widgets/WidgetGeometry.js"
        assertions = """
const assert = require("node:assert/strict")
const layouts = {
    edge: (screen, part) => screen[part]?.edge ?? "",
    settings: (screen, part) => screen[part],
    inset: screen => screen.bar?.size ?? 0,
    islandThickness: screen => screen.island?.size ?? 0,
}
const landscape = {x:0, y:0, width:1920, height:1080, devicePixelRatio:1,
    bar:{edge:"top", size:52}, dock:{edge:"bottom", iconSize:24}}
const portrait = {x:-720, y:-200, width:720, height:1280, devicePixelRatio:1.5,
    bar:{edge:"right", size:68}, dock:{edge:"right", iconSize:56}, island:{edge:"right", size:44}}
const read = s => screenInsets(s.width, s.height, layouts, s)
const original = read(landscape)
assert.deepEqual(original, {left:12, right:12, top:60, bottom:66})
// All three surfaces share a side. Do not apply DPR a second time.
assert.deepEqual(read(portrait), {left:12, right:234, top:12, bottom:12})
for (const edge of ["left","top","right","bottom"]) {
    portrait.island.edge = edge
    const r = read(portrait)
    const expected = {left:12, top:12, right:190, bottom:12}
    expected[edge] += 44
    assert.deepEqual(r, expected)
    const scale = fit(portrait.width, portrait.height, 620, 160, r)
    assert.equal(Math.round(scale * 620), portrait.width - r.left - r.right)
}
assert.deepEqual(read(landscape), original)
const tiny = read({...portrait, width:120, height:60})
assert.equal(tiny.left + tiny.right, 119)
assert.equal(tiny.top + tiny.bottom, 59)
"""
        result = subprocess.run(["node", "-e", module.read_text() + assertions],
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
