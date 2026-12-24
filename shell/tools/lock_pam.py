"""Read-only preflight for the quickshell PAM service (never authenticates)."""
import os
from pathlib import Path
import re
import stat

# Quickshell uses pam_start_confdir with /etc/pam.d explicitly. libpam's
# vendor-directory search is bypassed with an explicit config directory.
DEFAULT_DIR = Path('/etc/pam.d')
MAX_BYTES = 64 * 1024
TYPES = {'auth', 'account', 'password', 'session'}
CONTROLS = {'required', 'requisite', 'sufficient', 'optional', 'include', 'substack'}
RULE = re.compile(r'^(-?\w+)\s+(\[[^\]]+\]|\w+)\s+(\S+)(?:\s|$)')


def syntax_state(data):
    """Coarse PAM grammar only: do not interpret policy or claim it can unlock."""
    try:
        text = data.decode('utf-8')
    except UnicodeError:
        return 'invalid'
    if '\x00' in text or len(data) > MAX_BYTES:
        return 'invalid'
    has_auth = False
    continued = ''
    for raw in text.splitlines():
        line = raw.split('#', 1)[0].strip()
        if line.endswith('\\'):
            continued += line[:-1] + ' '
            continue
        line = (continued + line).strip()
        continued = ''
        if not line:
            continue
        # Debian-family service-wide include is supported. Presence of an include
        # does not prove that the target exists or that it permits authentication.
        if re.fullmatch(r'@include\s+\S+', line):
            has_auth = True
            continue
        match = RULE.match(line)
        if not match:
            return 'invalid'
        kind, control, _ = match.groups()
        if kind.lstrip('-') not in TYPES or (control not in CONTROLS and not control.startswith('[')):
            return 'invalid'
        has_auth = has_auth or kind.lstrip('-') == 'auth'
    return 'plausible' if has_auth and not continued else 'invalid'


def service_state(directory=DEFAULT_DIR):
    path = directory / 'quickshell'
    try:
        path.lstat()
    except FileNotFoundError:
        return 'missing'
    except OSError:
        return 'unreadable'
    try:
        # Symlinks to distro PAM services are valid; never wait on a FIFO.
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        with os.fdopen(fd, 'rb') as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                return 'unreadable'
            data = stream.read(MAX_BYTES + 1)
        return syntax_state(data)
    except OSError:
        return 'unreadable'


if __name__ == '__main__':
    state = service_state()
    print(state)
    raise SystemExit(0 if state == 'plausible' else 1)
