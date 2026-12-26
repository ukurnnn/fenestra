"""Real pointer and frame checks. Called only after GlassVisualTests verifies private Niri."""
import contextlib
import itertools
import json
from pathlib import Path
import subprocess
import time

import test_bar_edges_ipc as display
from wayland_pointer import VirtualPointer


def check_edges(test):
    from test_glass_visual_ipc import correlation

    root = Path(__file__).parent
    shell = Path(test.f.shell)
    display.inject(shell, "    id: rootShell\n", (root / "glass-edge-probe.qml.in").read_text())
    # Select a separate KDL control only on the QA host in the disposable
    # copy. Keep the production mapping, margins, masking and sizing code.
    adapter = shell.parent / "NativePanelBackdrop.qml"
    source = adapter.read_text()
    namespace = '"fenestra-liquid-glass-v2-r" + transformedRadius'
    test.assertEqual(source.count(namespace), 1)
    adapter.write_text(source.replace(namespace,
        'host?.objectName === "edge-xray-control" ? "fenestra-qa-edge-xray" : ' + namespace))

    def msg(*args):
        return subprocess.check_output(["niri", "msg", "--json", *args],
                                       env=test.f.env, text=True, timeout=6)

    def output():
        outputs = json.loads(msg("outputs"))
        test.assertEqual(len(outputs), 1)
        return next(iter(outputs.values()))

    def qa(*args):
        return test.call(*map(str, args), target="edgeQA")

    def state():
        return json.loads(qa("state"))

    def send(op, *args):
        pointer.send(op, int(time.monotonic() * 1000) & 0xffffffff, *args)
        pointer.send(4)
        test.assertGreaterEqual(pointer.lib.wl_display_roundtrip(pointer.display), 0)

    def move(x, y):
        send(1, x + 210, y + 140, width, height)

    def button(down):
        send(2, 0x110, int(down))
        display.until(state, lambda v: v[1] == down, "real drag button delivery")

    def position(dx, dy, gap):
        def origin(direction, extent):
            return gap if direction < 0 else extent-gap if direction > 0 else extent//2
        return origin(dx, width-420), origin(dy, height-280)

    def sample(x, y, pressed, generation, label):
        observed = display.until(state, lambda v: v[0] and v[1] == pressed
                                 and abs(v[2]-x) <= 1 and abs(v[3]-y) <= 1, label)
        test.assertEqual(observed[4], generation, (label, "lens remapped", observed))
        _, _, x, y = observed[:4]
        # Always sample the complete opposite shoulder, even if the nearest
        # edge and some of its reference pixels are beyond the output.
        bottom = y < 24
        band_y = y+265 if bottom else y+5
        frames = []
        for tick in (False, True, False):
            qa("tick", str(tick).lower())
            frame = test.frame(delay=.09)
            center = frame.pixel(width//2, height//2)[0]
            test.assertEqual(center > 127, tick, (label, "no new damage frame"))
            frames.append(frame)
        # Compare the entire visible lens except the deliberately changing
        # 6x6 marker. No temporal averaging that could hide a flashing frame.
        for row in range(max(y, 0), min(y+280, height)):
            if abs(row-height//2) <= 5:
                continue
            start = 3*(row*width + max(x, 0))
            stop = 3*(row*width + min(x+420, width))
            pixels = [f.data[start:stop] for f in frames]
            if pixels[0] != pixels[1] or pixels[1] != pixels[2]:
                test.fail(f"{label} unstable lens on row {row}")
        first = frames[0]
        if test.frames and pressed and x < 0 and y < 0:
            tag = f"edge-{scale}-xray-{xray}"
            for index, frame in enumerate(frames):
                header = f"P6\n{width} {height}\n255\n".encode()
                (test.frames/f"{tag}-{index}.ppm").write_bytes(header + frame.data)
        test.witness_call("configure", "1", "true")
        second = test.frame()
        test.witness_call("configure", "0", "true")
        if xray:
            # The live window inverts. Xray must keep sampling the separate
            # fixed Background, while outside pixels still follow the window.
            points = [(x+u, y+v) for u in (70, 120, 300, 350) for v in range(40, 240, 8)]
            same = sum(first.pixel(*p) == second.pixel(*p) for p in points)
            test.assertEqual(same, len(points), (label, "xray sampled the live window"))
            test.assertGreater(len({first.pixel(*p) for p in points}), 2, (label, "flat xray"))
        else:
            def profile(pair, delta):
                return [pair[0].pixel(xx, yy+delta)[0]-pair[1].pixel(xx, yy+delta)[0]
                        for xx in range(x+40, x+380, 5)
                        if 15 <= xx % 80 <= 65
                        for yy in range(band_y, band_y+10)]
            measured = profile((first, second), 0)
            scores = {d: correlation(measured, profile(reference, d)) for d in range(-12, 13)}
            best = max(scores, key=scores.get)
            shift = best, scores[best], scores[best]-scores[0]
            test.assertTrue(best < 0 if bottom else best > 0, (label, shift))
            test.assertGreaterEqual(abs(shift[0]), 2, (label, shift))
            test.assertGreater(shift[1], .75, (label, shift))
            test.assertGreater(shift[2], .01, (label, shift))
        print("edge stable", label, "rect", x, y, "xray" if xray else shift, flush=True)

    def set_scale(scale):
        subprocess.run(["niri", "msg", "output", name, "scale", str(scale)],
                       env=test.f.env, check=True, timeout=6)
        display.until(output, lambda v: abs(v["logical"]["scale"]-scale) < .001, "output scale")
        time.sleep(.5)

    initial = output()
    name = initial["name"]
    with test.witness_session(), test.f.shell_session(), contextlib.closing(VirtualPointer()) as pointer:
        test.wait_clean_scene()
        test.call("barVisible", "false")
        test.witness_call("optical", "true")
        test.witness_call("edgeMode")
        try:
            for scale in (1, 1.25):
                set_scale(scale)
                reference = []
                for phase in (0, 1):
                    test.witness_call("configure", str(phase), "true")
                    test.wait_maximized_witness()
                    reference.append(test.frame())
                test.witness_call("configure", "0", "true")
                width, height = reference[0].width, reference[0].height
                for xray in (False, True):
                    for dx, dy in itertools.product((-1, 0, 1), repeat=2):
                        if not (dx or dy):
                            continue
                        label = f"{scale=} {xray=} {dx=} {dy=}"
                        x, y = position(dx, dy, 16)
                        qa("place", x, y, str(xray).lower())
                        ready = display.until(state, lambda v: v[0], "edge lens map")
                        generation = ready[4]
                        move(x, y)
                        time.sleep(.08)
                        for gap in (16, 0, -8):
                            button(True)
                            x, y = position(dx, dy, gap)
                            move(x, y)
                            sample(x, y, True, generation, f"{label} {gap=} drag")
                            button(False)
                            sample(x, y, False, generation, f"{label} {gap=} rest")
                        qa("hide")
                        display.until(state, lambda v: not v[0], "edge lens removed")
        finally:
            qa("hide")
            set_scale(initial["logical"]["scale"])


def check_floating(test):
    """Cover native app geometry independently of layer-shell anchoring."""
    # Qt adds a client-side title bar on nested Wayland by default. The
    # marker and the Wayland move origin must both use the same 420x280
    # geometry as Niri's window rule. This environment belongs to just
    # this test case, leaving the independent fullscreen witness unchanged.
    test.f.env["QT_WAYLAND_DISABLE_WINDOWDECORATION"] = "1"
    fixture = Path(__file__).with_name("glass-floating-probe.qml.in")
    display.inject(Path(test.witness), "    id: harness\n", fixture.read_text())

    def call(*args):
        return subprocess.check_output(["qs", "ipc", "-p", test.witness, "call", "floatingQA", *args],
                                       env=test.f.env, text=True, timeout=5).strip()

    def msg(*args):
        return subprocess.check_output(["niri", "msg", *args], env=test.f.env, text=True, timeout=6)

    def geometry():
        for window in json.loads(msg("--json", "windows")):
            if window.get("title") != "Fenestra QA floating " + mode:
                continue
            test.assertTrue(window["is_floating"])
            layout = window["layout"]
            if layout["tile_pos_in_workspace_view"]:
                return [round(a+b) for a, b in zip(layout["tile_pos_in_workspace_view"],
                                                  layout["window_offset_in_tile"])] + layout["window_size"]
        return None

    def send(op, *args):
        pointer.send(op, int(time.monotonic() * 1000) & 0xffffffff, *args)
        pointer.send(4)
        test.assertGreaterEqual(pointer.lib.wl_display_roundtrip(pointer.display), 0)

    def sample(x, y, label):
        frames = []
        for tick in ("true", "false", "true"):
            call("tick", tick)
            frame = test.frame(delay=.10)
            green = frame.pixel(x+210, y+140)[1]
            test.assertEqual(green > 127, tick == "true", (label, "missing window marker", green))
            frames.append(frame)
        # Compare temporal changes in the glass only, excluding the moving
        # marker. A transparent window without any effect must also fail.
        points = [(xx, yy) for xx in range(x+12, x+408, 6)
                  for yy in range(y+12, y+268, 5) if abs(yy-y-140) > 8]
        if test.frames and x < 0 and y < 0 and label.endswith("drag"):
            frame = frames[0]
            header = f"P6\n{w} {h}\n255\n".encode()
            (test.frames/f"floating-{scale}-{mode}.ppm").write_bytes(header + frame.data)
        probe = [frames[0].pixel(*p) for p in points]
        for frame in frames[1:]:
            test.assertTrue(all(frame.pixel(*p) == v for p, v in zip(points, probe)),
                            (label, "flicker while repainting"))
        changed = sum(abs(v[0]-reference.pixel(*p)[0]) > 5 for p, v in zip(points, probe))
        test.assertGreater(changed, len(points)//20, (label, "missing glass", changed))
        print("floating stable", label, x, y, flush=True)

    def pos(direction, extent, gap):
        return gap if direction < 0 else extent-gap if direction > 0 else extent//2

    output, = json.loads(msg("--json", "outputs")).values()
    with test.witness_session(), test.f.shell_session(), contextlib.closing(VirtualPointer()) as pointer:
        test.wait_clean_scene()
        test.call("barVisible", "false")
        test.witness_call("optical", "true")
        test.witness_call("configure", "0", "true")
        test.wait_maximized_witness()
        try:
            for scale in ("1", "1.25"):
                msg("output", output["name"], "scale", scale)
                time.sleep(.65)
                test.wait_maximized_witness()
                reference = test.frame()
                w, h = reference.width, reference.height
                for mode in ("live", "xray"):
                    call("setProbeMode", mode)
                    display.until(geometry, lambda r: r and r[2:] == [420, 280], "floating app configure")
                    time.sleep(.5)
                    for dx, dy in itertools.product((-1, 0, 1), repeat=2):
                        if not (dx or dy):
                            continue
                        for gap in (16, 0, -8):
                            label = f"{scale=} {mode=} {dx=} {dy=} {gap=}"
                            x, y = pos(dx, w-420, gap), pos(dy, h-280, gap)
                            old = geometry()
                            send(1, old[0]+210, old[1]+140, w, h)
                            time.sleep(.07)
                            grabs = int(call("grabs"))
                            send(2, 0x110, 1)
                            try:
                                display.until(lambda: int(call("grabs")), lambda n: n > grabs, "xdg move grab")
                                send(1, x+210, y+140, w, h)
                                # The compositor springs from the old tile location at
                                # grab start. Wait for the marker before comparing frames.
                                call("tick", "true")
                                display.until(lambda: test.frame(delay=.07).pixel(x+210, y+140),
                                              lambda rgb: rgb[1] > 220 and rgb[0] < 30 and rgb[2] < 30,
                                              label + " dragged marker")
                                time.sleep(.25)
                                sample(x, y, label+" drag")
                            finally:
                                send(2, 0x110, 0)
                            display.until(geometry, lambda r: r and abs(r[0]-x) <= 1 and abs(r[1]-y) <= 1,
                                          label + " settled geometry")
                            time.sleep(.18)
                            sample(x, y, label+" rest")
                    call("setProbeMode", "off")
                    time.sleep(.4)
        finally:
            msg("output", output["name"], "scale", str(output["logical"]["scale"]))
