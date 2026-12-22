"""No display, actual desktop, microphone or network is accessed by these tests."""
import base64
import io
import os
from pathlib import Path
import shutil
import struct
import subprocess as sp
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest import mock

from shell.tools import capture

PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOoc9gAAA"
                       "KuAW/ZUcMpAAAAAElFTkSuQmCC")


def box(kind, data):
    return struct.pack(">I", 8 + len(data)) + kind + data


class CaptureBackendTests(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.TemporaryDirectory()
        self.addCleanup(self.home.cleanup)
        self.root = Path(self.home.name)
        self.image = self.root / "snow # & 100%.png"

    def test_scoped_actions_and_complete_files(self):
        calls = []

        def fake(args, **kw):
            calls.append(args)
            if args[0] == "slurp":
                return sp.CompletedProcess(args, 0, b"4,6 100x20\n", b"")
            self.image.write_bytes(PNG)
            return sp.CompletedProcess(args, 0)
        with mock.patch.object(capture.sp, "run", side_effect=fake), mock.patch.object(capture.hypr_ipc, "selected_backend", return_value="niri"):
            for mode in ("window", "screen", "area"):
                self.assertEqual(capture.main([mode, str(self.image)]), 0)
                self.image.unlink()
        self.assertIn("screenshot-window", calls[0])
        self.assertIn("screenshot-screen", calls[1])
        self.assertEqual(calls[-1], ["grim", "-g", "4,6 100x20", str(self.image)])
        with mock.patch.object(capture.hypr_ipc, "selected_backend", return_value="unknown"), mock.patch.object(capture.sp, "run") as run:
            self.assertEqual(capture.main(["window", str(self.image)]), 6)
            run.assert_not_called()
        for error, expected in ((b"", 2), (b"selection cancelled\n", 2), (b"Wayland connection failed", 1)):
            with mock.patch.object(capture.sp, "run", return_value=sp.CompletedProcess([], 1, b"", error)):
                self.assertEqual(capture.main(["area", str(self.image)]), expected)
        self.assertFalse(self.image.exists())
        self.image.write_bytes(PNG[:-7])
        self.assertFalse(capture.complete_png(self.image))
        self.assertEqual(capture.main(["screen", str(self.image)]), 1)
        self.assertEqual(self.image.read_bytes(), PNG[:-7])

    def test_copy_preserves_png_or_escaped_local_uri(self):
        self.image.write_bytes(PNG)
        calls = []

        def clipboard(args, **kw):
            calls.append((args, kw["stdin"].read() if "stdin" in kw else kw["input"]))
            return sp.CompletedProcess(args, 0)
        with mock.patch.object(capture.sp, "run", side_effect=clipboard):
            self.assertEqual(capture.main(["copy-image", str(self.image)]), 0)
            video = self.image.with_suffix(".mp4")
            track = box(b"trak", box(b"mdia", box(b"hdlr", b"\0" * 8 + b"vide")))
            video.write_bytes(box(b"ftyp", b"isom\0\0\0\0") + box(b"mdat", b"data") + box(b"moov", track))
            self.assertEqual(capture.main(["copy-video", str(video)]), 0)
        self.assertEqual(calls[0], (["wl-copy", "--type", "image/png"], PNG))
        self.assertEqual(calls[1], (["wl-copy", "--type", "text/uri-list"], (video.as_uri()+"\r\n").encode()))
        self.assertIn(b"%23", calls[1][1])
        self.assertEqual(capture.main(["copy-image", str(self.root / "removed.png")]), 3)

    def test_size_geometry_and_no_viewer_or_clipboard_for_stale_files(self):
        self.image.write_bytes(PNG)
        self.assertEqual(capture.png_size(self.image), (1, 1))
        token = capture.identity(self.image)
        self.assertEqual(capture.main(["check-image", str(self.image), token]), 0)
        replacement = self.image.with_suffix(".new")
        replacement.write_bytes(PNG)
        replacement.replace(self.image)
        with mock.patch.object(capture.sp, "Popen") as viewer, mock.patch.object(capture.sp, "run") as copy:
            for action in ("check-image", "open-image", "copy-image"):
                self.assertEqual(capture.main([action, str(self.image), token]), 3)
            viewer.assert_not_called()
            copy.assert_not_called()
        self.image.write_bytes(PNG[:-7])
        self.assertIsNone(capture.png_size(self.image))
        with mock.patch.object(capture.sp, "Popen") as viewer, mock.patch.object(capture.sp, "run") as copy:
            for action in ("check-image", "open-image", "copy-image", "open-video", "copy-video"):
                self.assertEqual(capture.main([action, str(self.image)]), 3)
            viewer.assert_not_called()
            copy.assert_not_called()
        self.image.unlink()
        for malformed in (b"0,0 0x40", b"entire desktop", b"0,0 20x10\n1,2 40x40"):
            with mock.patch.object(capture.sp, "run", return_value=sp.CompletedProcess([], 0, malformed, b"")) as run:
                self.assertEqual(capture.main(["area", str(self.image)]), 1)
                self.assertEqual(run.call_args_list, [mock.call(["slurp", "-d"], stdin=sp.DEVNULL, capture_output=True)])
            self.assertFalse(self.image.exists())

    def test_finalization_rejects_empty_truncated_or_unfinalized_mp4(self):
        video = self.root / "video.mp4"
        partial = box(b"ftyp", b"isom\0\0\0\0") + box(b"mdat", b"data")
        for payload in (b"", b"not a movie", partial, partial + box(b"moov", b"t"), partial + box(b"moov", b"t")[:-1]):
            with self.subTest(payload=payload):
                video.write_bytes(payload)
                self.assertNotEqual(capture.review(video), 0)
        track = box(b"trak", box(b"mdia", box(b"hdlr", b"\0" * 8 + b"vide")))
        video.write_bytes(partial + box(b"moov", track))
        with mock.patch.object(capture.shutil, "which", return_value=None), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(capture.review(video), 0)
            self.assertIn('"preview": ""', out.getvalue())

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "optional ffmpeg tools unavailable")
    def test_real_synthetic_video_validates_and_has_preview(self):
        video = self.root / "not-the-desktop.mp4"
        sp.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "color=c=red:s=64x48:r=8",
                "-t", "0.5", "-c:v", "mpeg4", "-threads", "1", str(video)], check=True)
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(capture.review(video), 0)
        self.assertIn("data:image/jpeg;base64,", out.getvalue())

    def test_record_selects_real_focused_output_without_audio(self):
        path = self.root / "clip.mp4"
        with mock.patch.object(capture.hypr_ipc, "selected_backend", return_value="niri"), \
             mock.patch.object(capture.shutil, "which", return_value="/test/wf-recorder"), \
             mock.patch.object(capture.sp, "run", return_value=sp.CompletedProcess([], 0, b'{"name":"DUMMY-7"}')), \
             mock.patch.object(os, "execv") as launch:
            capture.record(path)
        launch.assert_called_once_with("/test/wf-recorder", ["/test/wf-recorder", "-f", str(path), "--output", "DUMMY-7"])
