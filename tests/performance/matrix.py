"""Private, bounded Linux benchmark. Entry point: bash tests/performance/run.sh."""
from argparse import ArgumentParser
from contextlib import contextmanager, ExitStack
from itertools import product
from pathlib import Path
import json
import os
import re
import shutil
import signal
import subprocess as sp
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
SIZES = ((936, 1000), (1920, 1080))
STYLES = ("glass", "material", "classic")
SCALES = (1.0, 1.5)
HZ = os.sysconf("SC_CLK_TCK")
IDLE = 2.0
BEAT = 0.30
PAGES = ("fonts", "colors") * 3
STUBS = ("bluetoothctl", "cava", "checkupdates", "cliphist", "curl", "git", "loginctl",
         "nmcli", "pacman", "pactl", "playerctl", "powerprofilesctl", "systemctl", "wpctl")
BUS = """<busconfig><type>session</type><listen>unix:path={}</listen>
<policy context="default"><allow send_destination="*"/><allow receive_sender="*"/>
<allow own="*"/><allow user="*"/></policy></busconfig>"""


def emit(record):
    print(json.dumps(record, separators=(",", ":"), ensure_ascii=True), flush=True)


def call(args, env, check=True, timeout=4):
    return sp.run(args, env=env, stdin=sp.DEVNULL, capture_output=True, text=True,
                  check=check, timeout=timeout)


@contextmanager
def process(args, log, env):
    with log.open("wb") as stream:
        proc = sp.Popen(args, env=env, stdout=stream, stderr=sp.STDOUT,
                        stdin=sp.DEVNULL, start_new_session=True)
        try:
            yield proc
        finally:
            # Only groups started by this runner in its private PID namespace.
            try:
                os.killpg(proc.pid, signal.SIGTERM)
                proc.wait(timeout=2)
            except ProcessLookupError:
                proc.wait(timeout=2)
            except sp.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL)
                proc.wait(timeout=2)


def until(fn, proc, desc, timeout=10):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if proc.poll() is not None:
            raise RuntimeError(f"{desc}: process exited {proc.returncode}")
        value = fn()
        if value:
            return value
        time.sleep(0.015)
    raise RuntimeError(f"{desc}: timed out")


def directories(root):
    paths = dict(HOME=root/"home", XDG_CONFIG_HOME=root/"config", XDG_CACHE_HOME=root/"cache",
                 XDG_DATA_HOME=root/"data", XDG_STATE_HOME=root/"state")
    for p in paths.values():
        p.mkdir(mode=0o700, parents=True, exist_ok=True)
    return {k: str(v) for k, v in paths.items()}


def cpu(pid):
    # The comm field can contain spaces/parentheses; fields 14 and 15 are utime/stime.
    fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return (time.perf_counter(), int(fields[11]) + int(fields[12]))


def cpu_used(start, end):
    duration = end[0] - start[0]
    return {"seconds": round(duration, 3),
            "cpu_pct_one_core": round(100 * (end[1] - start[1]) / HZ / duration, 2)}


def memory(pid):
    text = Path(f"/proc/{pid}/smaps_rollup").read_text()
    return {s.lower()+"_mib": round(int(re.search(rf"^{s}:\s+(\d+) kB$", text, re.M)[1])/1024, 2)
            for s in ("Rss", "Pss")}


def software_renderer(log):
    # Include only a renderer line, not arbitrary logs or paths.
    for line in log.read_text(errors="replace").splitlines():
        if "llvmpipe" in line.lower():
            return re.search(r"llvmpipe[^)\n]*\)?", line, re.I)[0].split('"')[0][:100]
    return None


def exercise_lifecycle(ipc, env, proc, ready, cold_ms):
    def command(target, method, *args):
        return call(ipc+[target, method, *args], env, timeout=10).stdout

    def observe():
        return json.loads(command("benchlife", "snapshot"))

    def await_state(predicate, label):
        def read():
            state = observe()
            return state if predicate(state) else None
        return until(read, proc, label)

    def resting():
        start = cpu(proc.pid)
        time.sleep(IDLE)
        return cpu_used(start, cpu(proc.pid)) | memory(proc.pid)

    initial = await_state(lambda s: s["fixtureWindows"] == 1, "synthetic Niri event")
    if initial["centerOpen"] or initial["overviewLoaded"]:
        raise RuntimeError("expected cold, closed overlays")
    before = resting()
    for i in range(8):
        page = PAGES[i % len(PAGES)]
        command("controlcenter", "open", page)
        until(lambda: ready(page), proc, "page "+page)
        command("workspaceoverview", "toggle")
        await_state(lambda s: s["overviewOpen"] and not s["centerOpen"], "overview visible")
        command("workspaceoverview", "toggle")
        await_state(lambda s: not s["overviewOpen"], "overview closed")
    retained = observe()
    if not retained["overviewLoaded"] or retained["centerPages"] < 2:
        raise RuntimeError("expected warm retained pages before eviction")
    immediate = memory(proc.pid)
    quiet = time.perf_counter()
    time.sleep(15.5)
    cleared = await_state(lambda s: not s["overviewLoaded"] and s["centerPages"] == 1,
                          "15-second idle eviction")
    observed_after = time.perf_counter() - quiet
    after = resting()
    return dict(kind="lifecycle", cold_process_ipc_ms=round(cold_ms, 2), cycles=8,
                before=before, immediate=immediate, after=after, observed_after_s=round(observed_after, 2),
                initial_state=initial, immediate_state=retained, final_state=cleared)


def trial(parent, compositor_env, size, style, scale, i, lifecycle):
    with tempfile.TemporaryDirectory(dir=parent, prefix="trial-") as name:
        work = Path(name)
        env = dict(compositor_env, **directories(work))
        # Never let stale Quickshell IPC records from one trial affect another.
        trial_run = work / "run"
        trial_run.mkdir(0o700)
        (trial_run/env["WAYLAND_DISPLAY"]).symlink_to(
            Path(compositor_env["XDG_RUNTIME_DIR"])/env["WAYLAND_DISPLAY"])
        env["XDG_RUNTIME_DIR"] = str(trial_run)
        shell = shutil.copytree("/src/shell", Path(env["XDG_CONFIG_HOME"])/"quickshell")
        for default in shell.glob("*.default.json"):
            settings = json.loads(default.read_text())
            if default.name == "ui-style.default.json":
                settings["uiStyle"] = style
            if default.name == "font-config.default.json":
                settings["scale"] = scale
            (shell/default.name.replace(".default.", ".")).write_text(json.dumps(settings))
        entry = shell/"shell.qml"
        src = entry.read_text()
        anchor = "    id: rootShell\n"
        if src.count(anchor) != 1:
            raise RuntimeError("shell root observer anchor missing/ambiguous")
        observer = (HERE/"observer.qml.in").read_text()
        if lifecycle:
            observer += (HERE/"lifecycle.qml.in").read_text()
        entry.write_text(src.replace(anchor, anchor+observer))
        env.update(QT_QPA_PLATFORM="wayland", QSG_RHI_BACKEND="opengl", QSG_INFO="1",
                   FENESTRA_NIRI_GLASS="0", FENESTRA_NO_SHELL_UPDATE_CHECK="1",
                   PULSE_SERVER="unix:/no-audio", PIPEWIRE_REMOTE="no-audio", NO_COLOR="1")
        log = work/"qs.log"
        ipc = ["qs", "ipc", "-p", str(entry), "call"]
        launched = time.perf_counter()
        with process(["qs", "-p", str(entry)], log, env) as proc:
            try:
                def snap():
                    result = call(ipc+["bench", "snapshot"], env, check=False, timeout=10)
                    return json.loads(result.stdout) if result.returncode == 0 and result.stdout.strip() else None

                def ready(page):
                    s = snap()
                    return s if s and s["page"] == page and s["ready"] else None

                def startup():
                    try:
                        return snap()
                    except sp.TimeoutExpired:
                        return None
                until(startup, proc, "Quickshell IPC", timeout=25)
                if lifecycle:
                    cold_ms = 1000 * (time.perf_counter() - launched)
                    state = snap()
                    if (state["width"], state["height"], state["style"], state["scale"]) != (*size, style, scale):
                        raise RuntimeError("unexpected lifecycle configuration")
                    return exercise_lifecycle(ipc, env, proc, ready, cold_ms) | dict(
                        size=size, style=style, scale=scale, qs_renderer=software_renderer(log),
                        host_load_1m_5m_15m=os.getloadavg())
                for page in ("fonts", "colors"):  # measure warm navigation, not first construction
                    call(ipc+["controlcenter", "open", page], env, timeout=10)
                    until(lambda: ready(page), proc, "warm "+page)
                time.sleep(0.6)
                before = ready("colors")
                if not before or (before["width"], before["height"]) != size or (
                        before["style"], before["scale"]) != (style, scale):
                    raise RuntimeError(f"mismatched effective configuration: {before}")
                start = cpu(proc.pid)
                time.sleep(IDLE)
                idle = cpu_used(start, cpu(proc.pid)) | memory(proc.pid)
                between = ready("colors")
                if not between:
                    raise RuntimeError("lost idle Control Center")
                idle["qt_submissions"] = between["frames"] - before["frames"]
                latencies = []
                start = cpu(proc.pid)
                for page in PAGES:
                    command_start = time.perf_counter()
                    call(ipc+["controlcenter", "open", page], env, timeout=10)
                    until(lambda: ready(page), proc, "navigation "+page)
                    elapsed = time.perf_counter()-command_start
                    latencies.append(round(elapsed * 1000, 2))
                    time.sleep(max(0, BEAT-elapsed))
                active = cpu_used(start, cpu(proc.pid)) | memory(proc.pid)
                last = ready(PAGES[-1])
                if not last:
                    raise RuntimeError("lost active Control Center")
                active["qt_submissions"] = last["frames"] - between["frames"]
                return dict(kind="trial", size=list(size), style=style, scale=scale, repeat=i,
                            idle=idle, active=active, route_ready_ms=latencies,
                            qs_renderer=software_renderer(log), host_load_1m_5m_15m=os.getloadavg())
            except Exception:
                # The sandbox can see no personal configs. Keep logs off successful reports.
                print(log.read_text(errors="replace")[-3500:], file=sys.stderr)
                raise


def output(size, cases, lifecycle=False):
    with tempfile.TemporaryDirectory(dir="/tmp", prefix="private-") as name, ExitStack() as stack:
        root = Path(name)
        runtime = root/"run"
        runtime.mkdir(0o700)
        stubs = root/"bin"
        stubs.mkdir()
        for name in STUBS:
            (stubs/name).symlink_to("/usr/bin/false")
        env = dict(os.environ, **directories(root), XDG_DATA_DIRS=str(root/"empty-share"),
                   XDG_RUNTIME_DIR=str(runtime), PATH=str(stubs)+":/usr/bin",
                   DBUS_SESSION_BUS_ADDRESS="unix:path="+str(runtime/"bus"),
                   DBUS_SYSTEM_BUS_ADDRESS="unix:path="+str(runtime/"no-system-bus"))
        busconfig = root/"bus.conf"
        busconfig.write_text(BUS.format(runtime/"bus"))
        bus = stack.enter_context(process(["dbus-daemon", "--nofork", "--nopidfile",
                                           "--config-file="+str(busconfig)], root/"bus.log", env))
        until(lambda: (runtime/"bus").is_socket(), bus, "private D-Bus")
        call(["gdbus", "call", "--session", "--dest", "org.freedesktop.DBus",
              "--object-path", "/org/freedesktop/DBus", "--method", "org.freedesktop.DBus.ListNames"], env)
        qml = root/"host.qml"
        qml.write_text((HERE/"host.qml.in").read_text().replace("@WIDTH@", str(size[0]))
                       .replace("@HEIGHT@", str(size[1])))
        host = stack.enter_context(process(["qml6", str(qml)], root/"host.log",
                                           dict(env, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software")))
        until(lambda: (runtime/"fenestra-perf-host").is_socket(), host, "offscreen parent")
        niri_config = root/"niri.kdl"
        niri_config.write_text("hotkey-overlay { skip-at-startup; }\n")
        niri_log = root/"niri.log"
        niri = stack.enter_context(process(["niri", "-c", str(niri_config)], niri_log,
                                           dict(env, WAYLAND_DISPLAY="fenestra-perf-host", RUST_LOG="niri=info,smithay=info")))
        niri_socket = until(lambda: next(runtime.glob("niri.*.sock"), None), niri, "private Niri")
        display = until(lambda: next((p.name for p in runtime.glob("wayland-*") if p.is_socket()), None),
                        niri, "private Wayland")
        env.update(NIRI_SOCKET=str(niri_socket), WAYLAND_DISPLAY=display)
        def output_ready():
            response = call(["niri", "msg", "--json", "outputs"], env, check=False)
            if response.returncode:
                return None
            raw = json.loads(response.stdout)
            if len(raw) != 1:
                return None
            o = next(iter(raw.values()))
            g = o.get("logical") or {}
            return o if (g.get("width"), g.get("height")) == size else None

        real = until(output_ready, niri, "virtual output dimensions")
        mode = real["modes"][real["current_mode"]]
        emit(dict(kind="output", size=size, refresh_mhz=mode["refresh_rate"],
                  compositor_renderer=software_renderer(niri_log)))
        if lifecycle:
            sample = root/"sample.qml"
            sample.write_bytes((HERE/"sample.qml.in").read_bytes())
            stack.enter_context(process(["qml6", str(sample)], root/"sample.log",
                                        dict(env, QT_QPA_PLATFORM="wayland", QT_QUICK_BACKEND="software")))
        for style, scale, i in cases:
            emit(trial(root, env, size, style, scale, i, lifecycle))


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--repeats", type=int, default=2, choices=(1, 2, 3))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--lifecycle", action="store_true", help="one cold start and an eight-cycle idle-release check")
    mode.add_argument("--smoke", action="store_true", help="one Glass/100%% trial at 936x1000")
    args = parser.parse_args()
    if not os.environ.get("BENCH_REVISION") or (HERE != Path("/src/bench")
            or Path("/dev/dri").exists() or Path("/sys/class/drm").exists()):
        parser.error("run via the isolated run.sh entry point")
    versions = {cmd: call([cmd, "--version"], os.environ).stdout.strip() for cmd in ("qs", "niri")}
    cpu_name = re.search(r"^model name\s*:\s*(.+)", Path("/proc/cpuinfo").read_text(), re.M)
    emit(dict(kind="setup", logical_cpus=os.cpu_count(), host_load_1m_5m_15m=os.getloadavg(),
              revision=os.environ["BENCH_REVISION"], version=1, **versions,
              cpu_model=cpu_name[1] if cpu_name else "unknown", tick_hz=HZ, has_gpu_device=False,
              idle_seconds=IDLE, navigation_count=len(PAGES), spacing_seconds=BEAT,
              repeats=1 if args.smoke or args.lifecycle else args.repeats, smoke=args.smoke, lifecycle=args.lifecycle,
              qt=(call(["qmake6", "-query", "QT_VERSION"], os.environ).stdout.strip()
                  if shutil.which("qmake6") else None),
              latency="IPC start to observed ready page, includes CLI and polling"))
    for size in (SIZES[:1] if args.smoke or args.lifecycle else SIZES):
        # Alternate order per repetition to avoid making one style always last.
        combinations = list(product(STYLES, SCALES))
        cases = [(s, k, i) for i in range(1, args.repeats+1)
                 for s, k in (combinations if i % 2 else reversed(combinations))]
        if args.lifecycle:
            output(size, [("material", 1.0, 1)], lifecycle=True)
        else:
            output(size, [("glass", 1.0, 1)] if args.smoke else cases)


if __name__ == "__main__":
    main()
