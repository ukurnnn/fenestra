"""Private AMD presentation/readiness benchmark. Run via launch.sh, not on a login session."""

from pathlib import Path
import collections, json, math, os, re, shutil, signal, statistics, subprocess as sp, sys, time
from contextlib import ExitStack
# The same isolated process and readiness helpers as the software matrix.
sys.path.insert(0, '/src/bench')
import matrix as m
R = Path('/result')
START = time.monotonic()
HZ = os.sysconf('SC_CLK_TCK')
assert Path('/dev/dri/renderD128').is_char_device() and (not list(Path('/dev/dri').glob('card*'))) and (not Path('/dev/input').exists()) and (not Path('/run/user/1000/bus').exists())

def emit(kind, **k):
    with (R / 'data.jsonl').open('a') as f:
        print(json.dumps(dict(kind=kind, **k), separators=(',', ':')), file=f, flush=True)

def cmd(a, e, to=8, check=True):
    r = sp.run(a, env=e, stdin=sp.DEVNULL, stdout=sp.PIPE, stderr=sp.PIPE, text=True, timeout=to)
    if check and r.returncode:
        raise RuntimeError(f'{a}: {r.stderr[-350:]}')
    return r

def hw(s):
    return ('radeon' in s.lower() or 'polaris' in s.lower()) and (not re.search('llvmpipe|softpipe|swrast|lavapipe|software rasterizer', s, re.I))

def renderer(file):
    for line in file.read_text(errors='replace').splitlines():
        if hw(line) and re.search('renderer|GL_RENDERER|OpenGL VENDOR', line, re.I):
            return re.sub('\\x1b\\[[0-9;]*m', '', line.strip())[:380]
    return None

# Read only aggregate counters for this PID and any descendants. A process may exit mid-sample.
def process_stat(n):
    p = Path('/proc', str(n))
    stat = p.joinpath('stat').read_text().rsplit(')', 1)[1].split()
    sm = p.joinpath('smaps_rollup').read_text()
    kids = set()
    for f in p.glob('task/*/children'):
        try:
            kids.update(map(int, f.read_text().split()))
        except (ProcessLookupError, FileNotFoundError):
            pass
    return (dict(
        cpu=int(stat[11]) + int(stat[12]),
        wait=int(stat[13]) + int(stat[14]),
        rss=int(re.search('^Rss:\\s+(\\d+)', sm, re.M)[1]),
        pss=int(re.search('^Pss:\\s+(\\d+)', sm, re.M)[1]),
    ), kids)

def measure(p):
    t = time.monotonic()
    pid = p.pid
    main, k = process_stat(pid)
    stack = list(k)
    seen = {pid}
    group = [main]
    while stack:
        n = stack.pop()
        if n in seen:
            continue
        seen.add(n)
        try:
            v, k = process_stat(n)
            group.append(v)
            stack.extend(k)
        except (FileNotFoundError, ProcessLookupError, PermissionError, AttributeError, TypeError, IndexError):
            pass
    # Multiple file descriptors may refer to a single DRM client.
    clients = {}
    for f in Path('/proc', str(pid), 'fdinfo').iterdir():
        try:
            ss = f.read_text()
        except (FileNotFoundError, ProcessLookupError):
            continue
        name = re.search('^drm-driver:\\s*(\\w+)', ss, re.M)
        cid = re.search('^drm-client-id:\\s*(\\d+)', ss, re.M)
        if name and cid and (name[1] == 'amdgpu'):
            clients[cid[1]] = sum((int(v) for v in re.findall('^drm-engine-gfx:\\s*(\\d+) ns', ss, re.M)))
    return dict(
        t=round(t - START, 4),
        cpu=main['cpu'] / HZ,
        tree_cpu=sum((i['cpu'] + i['wait'] for i in group)) / HZ,
        rss_mib=round(main['rss'] / 1024, 3),
        pss_mib=round(main['pss'] / 1024, 3),
        tree_rss_mib=round(sum((i['rss'] for i in group)) / 1024, 3),
        tree_pss_mib=round(sum((i['pss'] for i in group)) / 1024, 3),
        processes=len(group),
        amdgpu_client_ids=sorted(clients),
        gfx_engine_busy_ns=sum(clients.values()),
        load=os.getloadavg(),
    )

def idle(p, seconds):
    start = time.monotonic()
    samples = []
    for i in range(seconds // 5 + 1):
        time.sleep(max(0, start + i * 5 - time.monotonic()))
        s = measure(p)
        samples.append(s)
        emit('idle-sample', **s)
    a, b = (samples[0], samples[-1])
    delta = b['t'] - a['t']
    emit(
        'idle',
        seconds=round(delta, 3),
        cpu_pct_one_core=round(100 * (b['cpu'] - a['cpu']) / delta, 3),
        tree_cpu_pct_one_core=round(100 * (b['tree_cpu'] - a['tree_cpu']) / delta, 3),
        median_rss_mib=statistics.median((s['rss_mib'] for s in samples)),
        median_pss_mib=statistics.median((s['pss_mib'] for s in samples)),
        median_tree_rss_mib=statistics.median((s['tree_rss_mib'] for s in samples)),
        median_tree_pss_mib=statistics.median((s['tree_pss_mib'] for s in samples)),
        max_load=max((s['load'][0] for s in samples)),
        min_load=min((s['load'][0] for s in samples)),
        gfx_engine_pct=round(100 * (b['gfx_engine_busy_ns'] - a['gfx_engine_busy_ns']) / 1000000000.0 / delta, 4) if a['amdgpu_client_ids'] == b['amdgpu_client_ids'] else None,
    )

def run():
    home = Path('/tmp/home')
    rt = Path('/run/private')
    for p in (home / '.config', home / '.cache', home / '.local/share/applications', home / '.local/state', rt):
        p.mkdir(mode=448, parents=True, exist_ok=True)
    (home / '.local/share/applications/fenestra-fixture.desktop').write_text('[Desktop Entry]\nType=Application\nName=Fenestra Fixture\nExec=/usr/bin/true\nIcon=application-x-executable\n')
    env = dict(
        os.environ,
        XDG_CONFIG_HOME=str(home / '.config'),
        XDG_CACHE_HOME=str(home / '.cache'),
        XDG_DATA_HOME=str(home / '.local/share'),
        XDG_STATE_HOME=str(home / '.local/state'),
        XDG_DATA_DIRS='/usr/share',
        DBUS_SESSION_BUS_ADDRESS='unix:path=' + str(rt / 'bus'),
        DBUS_SYSTEM_BUS_ADDRESS='unix:path=/no-system-bus',
        WLR_RENDER_DRM_DEVICE='/dev/dri/renderD128',
        FENESTRA_NO_SHELL_UPDATE_CHECK='1',
        FENESTRA_NIRI_GLASS='0',
        PIPEWIRE_REMOTE='no-audio',
        PULSE_SERVER='unix:/no-audio',
    )
    stub = Path('/tmp/stubs')
    stub.mkdir()
    for name in m.STUBS:
        (stub / name).symlink_to('/usr/bin/false')
    env['PATH'] = str(stub) + ':' + env['PATH']
    cfg = shutil.copytree('/src/shell', home / '.config/quickshell')
    for f in cfg.glob('*.default.json'):
        (cfg / f.name.replace('.default.', '.')).write_bytes(f.read_bytes())
    share = Path('/tmp/share')
    share.mkdir()
    (share / 'icons').symlink_to('/usr/share/icons', target_is_directory=True)
    # Real icon theme, but one synthetic .desktop only; no personal application catalog.
    env['XDG_DATA_DIRS'] = str(share)
    entry = cfg / 'shell.qml'
    src = entry.read_text()
    anchor = '    id: rootShell\n'
    assert src.count(anchor) == 1
    entry.write_text(src.replace(anchor, anchor + Path('/runner/observer.inc').read_text()))
    buscfg = Path('/tmp/bus.conf')
    buscfg.write_text(m.BUS.format(rt / 'bus'))
    (home / 'sway.conf').write_text('output * mode 1280x720\ndefault_border none\n')
    (home / 'niri.kdl').write_text('hotkey-overlay { skip-at-startup; }\n')
    with ExitStack() as st:
        bus = st.enter_context(m.process(['dbus-daemon', '--nofork', '--nopidfile', '--config-file=' + str(buscfg)], R / 'bus.log', env))
        m.until(lambda: (rt / 'bus').is_socket(), bus, 'private bus')
        host = st.enter_context(m.process(['sway', '-d', '-c', str(home / 'sway.conf')], R / 'sway.log', dict(
            env,
            WLR_BACKENDS='headless',
            WLR_RENDERER='gles2',
            WLR_LIBINPUT_NO_DEVICES='1',
        )))
        m.until(lambda: (rt / 'wayland-1').is_socket(), host, 'private headless Sway')
        e = dict(env, WAYLAND_DISPLAY='wayland-1', RUST_LOG='niri=info,smithay=info')
        n = st.enter_context(m.process(['niri', '-c', str(home / 'niri.kdl')], R / 'niri.log', e))
        m.until(lambda: (rt / 'wayland-2').is_socket(), n, 'private nested Niri')
        sock = m.until(lambda: next(rt.glob('niri.wayland-2.*.sock'), None), n, 'Niri IPC')
        sw = next(rt.glob('sway-ipc*.sock'))
        cmd(['swaymsg', '-s', str(sw), 'fullscreen', 'enable'], e)
        env.update(WAYLAND_DISPLAY='wayland-2', NIRI_SOCKET=str(sock), XDG_CURRENT_DESKTOP='niri', XDG_SESSION_DESKTOP='niri', QT_QPA_PLATFORM='wayland', QSG_RHI_BACKEND='opengl', QSG_INFO='1', QT_WAYLAND_DISABLE_WINDOWDECORATION='1')

        def valid():
            outs = json.loads(cmd(['niri', 'msg', '-j', 'outputs'], env).stdout)
            key = next(iter(outs))
            v = outs[key]
            mode = v['modes'][v['current_mode']]
            return mode if (mode['width'], mode['height']) == (1280, 720) else None
        mode = m.until(valid, n, '1280x720 virtual output')
        sm = Path('/tmp/sample.qml')
        sm.write_text(Path('/src/bench/sample.qml.in').read_text())
        st.enter_context(m.process(['qml6', str(sm)], R / 'sample.log', dict(env, QT_QUICK_BACKEND='software')))
        p = st.enter_context(m.process(['qs'], R / 'qs.log', env))
        log = R / 'qs.log'

        def ipc(*s, check=True):
            return cmd(['qs', 'ipc', '--pid', str(p.pid), 'call', *s], env, check=check).stdout.strip()
        m.until(lambda: ipc('style', 'current', check=False) == 'material', p, 'ready Material', timeout=30)
        rend = m.until(lambda: renderer(log), p, 'confirmed non-software AMD QS renderer', timeout=15)
        assert measure(p)['amdgpu_client_ids'], 'no AMD render FD in Fenestra'
        assert renderer(R / 'niri.log') and renderer(R / 'sway.log'), 'one of the compositor renderers was not verifiably AMD'
        emit(
            'setup',
            revision=env['REV'],
            mode=mode,
            qs=cmd(['qs', '--version'], env).stdout.strip(),
            niri=cmd(['niri', '--version'], env).stdout.strip(),
            qt=cmd(['qmake6', '-query', 'QT_VERSION'], env).stdout.strip(),
            renderer_qs=rend,
            renderer_niri=renderer(R / 'niri.log'),
            renderer_sway=renderer(R / 'sway.log'),
            cpus=os.cpu_count(),
            initial_load=os.getloadavg(),
            test_time_utc=time.strftime('%FT%TZ', time.gmtime()),
            method='Fenestra via qs; normal public overlay IPC; read-only first ready frameSwapped observer, not physical scanout or animation completion; 1280x720 Material/100%, private 1-app desktop; no real user input or services.',
        )
        # Initial caches settle before the closed-overlay idle window.
        time.sleep(8)
        cold_only = os.environ.get("HWBENCH_MODE", "full") == "cold-only"
        if not cold_only:
            idle(p, 75)
        kinds = ('controlcenter', 'launcher', 'workspaceoverview')

        def act(kind):
            assert ipc('hwbench', 'arm', kind) == 'true'
            # Same wall clock as the Qt frameSwapped observer (whose Date.now has ms resolution).
            t0 = time.time_ns()
            if kind == 'controlcenter':
                ipc(kind, 'open', 'colors')
            else:
                ipc(kind, 'toggle')
            first = m.until(lambda: v if (v := int(ipc('hwbench', 'frame'))) else None, p, 'first ready frame ' + kind, timeout=8)
            latency = first - t0 / 1000000.0
            if latency < -1 or latency > 8000:
                raise ValueError((kind, latency))
            assert ipc(kind, 'isOpen') == 'true'
            ipc(kind, 'toggle')
            assert ipc(kind, 'isOpen') == 'false'
            time.sleep(0.13)
            return round(latency, 2)
        obs = {k: [] for k in kinds}
        for k in kinds:
            emit('cold-open', overlay=k, ms=act(k))
        if cold_only:
            emit('done', success=True, mode='cold-only', total_s=round(time.monotonic() - START, 2))
            return
        for i in range(32):
            for j in range(len(kinds)):
                k = kinds[(i + j) % 3]
                ms = act(k)
                obs[k].append(ms)
                emit('open', overlay=k, round=i, ms=ms)
        for k, arr in obs.items():
            a = sorted(arr)
            emit(
                'latency',
                overlay=k,
                n=len(a),
                median_ms=statistics.median(a),
                p95_ms=a[math.ceil(0.95 * len(a)) - 1],
                min_ms=min(a),
                max_ms=max(a),
            )
        emit('done', success=True, total_s=round(time.monotonic() - START, 2))
if __name__ == '__main__':
    run()
