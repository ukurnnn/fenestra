#!/usr/bin/env python3
"""Optional actual-GLES gradient probe for the pinned compositor shaders.

Compile a small surfaceless EGL executable and compare the real three-pass
blur kernels with RGBA8 and RGBA16F intermediates, both writing a 10-bit
output. This measures rendering math, not the full Niri integration.
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

import numpy as np


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("shader_dir", type=Path)
    args = parser.parse_args()
    shader_dir = args.shader_dir.resolve()
    shaders = [shader_dir / name for name in (
        "blur_down.frag", "blur_up.frag", "postprocess.frag"
    )]
    if not all(path.is_file() for path in shaders):
        parser.error("supply the pinned Niri src/render_helpers/shaders directory")

    with tempfile.TemporaryDirectory(prefix="fenestra-glass-precision-") as tmp:
        work = Path(tmp)
        executable = work / "probe"
        source = Path(__file__).with_suffix(".c")
        subprocess.run(["cc", "-O2", str(source), "-lEGL", "-lGLESv2",
                        "-lm", "-o", str(executable)], check=True)
        w, h = 512, 256
        image = np.empty((h, w, 4), dtype=np.uint8)
        x, y = np.meshgrid(np.linspace(0, 1, w), np.linspace(0, 1, h))
        for i, (off, mx, my) in enumerate([(15, 13, 35), (17, 18, 40), (26, 35, 45)]):
            image[:, :, i] = np.clip(
                np.round(off + mx*x + my*y + 4*np.sin(x*5 + y*4)), 0, 255
            )
        image[:, :, 3] = 255
        image[:40, :, :3] = [15, 17, 26]
        image.tofile(work / "input.raw")
        subprocess.run([str(executable), *map(str, shaders), str(work / "input.raw"),
                        str(work)], check=True,
                       env={**os.environ, "EGL_PLATFORM": "surfaceless"})

        def load(label):
            data = np.fromfile(work / f"ten-{label}.raw", dtype=np.uint32).reshape(h, w)
            return np.stack([(data >> (10*i)) & 1023 for i in range(3)], axis=-1).astype(float)

        baseline = load("u8-no-dither-clear")
        precise = load("fp16-no-dither-clear")
        noise = load("fp16-no-dither-noise")
        flat_slice = np.s_[5:25, 20:-20]
        gradient_slice = np.s_[60:230, 20:-20]
        # Verify true white noise was disabled, and our positive control
        # can detect its presence.
        assert np.all(baseline[flat_slice].std(axis=(0, 1)) == 0)
        assert np.all(precise[flat_slice].std(axis=(0, 1)) == 0)
        assert np.all(noise[flat_slice].std(axis=(0, 1)) > 1)
        old = baseline[gradient_slice]
        new = precise[gradient_slice]
        old_levels = len(np.unique(old[:, :, 0]))
        new_levels = len(np.unique(new[:, :, 0]))
        old_curv = np.diff(old, 2, axis=1).std(axis=(0, 1))
        new_curv = np.diff(new, 2, axis=1).std(axis=(0, 1))
        print(f"red gradient levels: {old_levels} -> {new_levels}")
        print(f"gradient curvature (10-bit LSB): {old_curv} -> {new_curv}")
        print("difference caused by enabling GL_DITHER:",
              np.abs(load("u8-dither-clear") - baseline).max())
        print("precision confirms zero-noise uniformity and smoother gradual shading")
        assert new_levels >= old_levels * 2
        assert np.all(new_curv < old_curv * 0.8)


if __name__ == "__main__":
    main()
