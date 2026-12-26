"""Drag the real Settings header beyond the bottom stop, then along it."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
import json
from pathlib import Path
import time

import test_bar_edges_ipc as display
from wayland_pointer import VirtualPointer


HOOK = """
    property int qaLost: 0
    property int qaMoves: 0
    property int qaOverflow: 0
    Connections {
        target: nativeBackdrop
        function onEngagedChanged() {
            if (panelDragArea.pressed && !nativeBackdrop.engaged) root.qaLost++
        }
    }
    Connections {
        target: panel
        function onXChanged() { if (panelDragArea.pressed) root.qaMoves++ }
        function onYChanged() {
            if (panelDragArea.pressed && (panel.y < 0 || panel.y + panel.height > root.height))
                root.qaOverflow++
        }
    }
    IpcHandler {
        target: "settingsDrag"
        function legacy(): void {
            nativeBackdrop.legacySettings = true
            nativeBackdrop.requested = true
        }
        function read(): string {
            return JSON.stringify({rect:[panel.x,panel.y,panel.width,panel.height],
                height:root.height, ready:nativeBackdrop.engaged && root.activePage && panel.presentationProgress === 1,
                pressed:panelDragArea.pressed, lost:root.qaLost, moves:root.qaMoves,
                overflow:root.qaOverflow, generation:nativeBackdrop.mappingGeneration,
                namespace:nativeBackdrop.mappedNamespace})
        }
    }
"""


def check_settings_drag(test, native, legacy_optics=False):
    display.inject(Path(test.f.shell).parent / "ControlCenter.qml", "    id: root\n", HOOK)
    # A stationary high-frequency texture makes a one-frame loss of blur
    # measurable through a clear strip across the top of the moving panel.
    display.inject(Path(test.witness), "        id: app\n", """
        Repeater {
            model: Math.ceil(app.width / 12)
            delegate: Rectangle {
                required property int index
                x: index * 12; width: 12; height: app.height
                color: index % 2 ? "#ffffff" : "#000000"
                z: 2
            }
        }
""")

    def read():
        return json.loads(test.call("read", target="settingsDrag"))

    def send(op, *args):
        pointer.send(op, int(time.monotonic() * 1000) & 0xffffffff, *args)
        pointer.send(4)
        test.assertGreaterEqual(pointer.lib.wl_display_roundtrip(pointer.display), 0)

    def move(x, y):
        send(1, x, y, width, height)

    def capture():
        frames = []
        while time.monotonic() < deadline:
            frame = test.frame(delay=0)
            # Save only the region under inspection, in output coordinates.
            row = (strip_y * width + width//2 - 100) * 3
            frames.append(frame.data[row:row+600:3])
        return frames

    with test.witness_session(), test.f.shell_session(), closing(VirtualPointer()) as pointer:
        test.wait_clean_scene()
        test.call("configure", "glass", "false", "1", "top")
        test.witness_call("configure", "0", "true")
        test.wait_maximized_witness()
        test.call("open", "shellupdates", target="controlcenter")
        for legacy in ([False, True] if native else [True]):
            if legacy:
                # The Sway lane verifies mapping lifetime only. Native CI
                # additionally exercises both compositor material profiles.
                test.call("legacy", target="settingsDrag")
            start = display.until(read, lambda v: v["ready"] and
                                  (not legacy or v["namespace"] == "fenestra-controlcenter-glass"),
                                  "configured Settings backing")
            time.sleep(.45)
            start = read()
            frame = test.frame()
            width, height = frame.width, frame.height
            x, y, w, h = start["rect"]
            # The top bar reserves space. A full-output synthetic host
            # misses the actual Settings viewport and the drag clamp.
            origin = height-start["height"]
            press_x = x + w//2
            bottom = height-h
            strip_y = bottom+6
            move(press_x, origin+y+5)
            time.sleep(.07)
            send(2, 0x110, 1)
            try:
                display.until(read, lambda v: v["pressed"], "grab Settings title strip")
                move(press_x, bottom+50)
                display.until(read, lambda v: v["rect"][1]+v["rect"][3] == v["height"],
                              "panel touches bottom")
                # The legacy optics legitimately vary with horizontal lens
                # position. Compare absolute pixels at the same geometry, and
                # compare consecutive frames during smooth horizontal motion.
                # Begin both phases after the bottom stop has been presented.
                time.sleep(.25)
                deadline = time.monotonic()+3
                with ThreadPoolExecutor(max_workers=1) as pool:
                    samples = pool.submit(capture)
                    i = 0
                    while time.monotonic() < deadline:
                        # Repeated requests beyond the stop must never flash,
                        # even when the displayed geometry remains unchanged.
                        move(press_x, bottom+50+i%5)
                        i += 1
                        time.sleep(1/60)
                    stationary = samples.result()
                stationary_end = read()
                deadline = time.monotonic()+3
                with ThreadPoolExecutor(max_workers=1) as pool:
                    samples = pool.submit(capture)
                    i = 0
                    while time.monotonic() < deadline:
                        # Start at zero displacement, eliminating an artificial
                        # 60-pixel jump between the first two captured frames.
                        move(press_x + 60 - abs((i*3+60) % 240 - 120), bottom+50+i%5)
                        i += 1
                        time.sleep(1/60)
                    rows = samples.result()
                end = read()
            finally:
                send(2, 0x110, 0)
            print("Settings continuous drag", start, end, len(rows), flush=True)
            test.assertTrue(end["pressed"])
            test.assertGreater(end["moves"] - start["moves"], 10)
            test.assertEqual(end["lost"], start["lost"], "native lens switched off during drag")
            test.assertEqual(end["generation"], start["generation"], "remapped while dragging")
            test.assertEqual(end["overflow"], start["overflow"], "published an unclamped position")
            test.assertGreaterEqual(len(stationary), 6)
            test.assertGreaterEqual(len(rows), 6)
            test.assertEqual(stationary_end["lost"], start["lost"], "lens lost under stationary pressure")
            test.assertEqual(stationary_end["generation"], start["generation"], "remapped at bottom stop")
            test.assertEqual(stationary_end["overflow"], start["overflow"], "published an unclamped position at bottom stop")
            if native or legacy_optics:
                def mean_difference(a, b):
                    return sum(abs(x-y) for x,y in zip(a,b))/len(a)
                stable_errors = [mean_difference(row, stationary[0]) for row in stationary]
                moving_errors = [mean_difference(a,b) for a,b in zip(rows, rows[1:])]
                print("Settings stationary strip max mean difference", max(stable_errors), flush=True)
                print("Settings moving strip max adjacent mean difference", max(moving_errors), flush=True)
                # Same threshold in each phase: fixed geometry detects unwanted
                # drift; consecutive movement samples catch abrupt optical loss.
                test.assertLess(max(stable_errors), 5, stable_errors)
                test.assertLess(max(moving_errors), 5, moving_errors)
            time.sleep(.5)
