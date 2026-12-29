"""Fenestra Installer 2.1. Native UTF-8 terminal view over the Bash planner."""
from contextlib import contextmanager
import hashlib
import math
import os
from pathlib import Path
import re
import select
import signal
import subprocess
import sys
import termios
import textwrap
import tty

from health import services
from in_shell_update import target_dir, SLOT
from maintenance import inspect_snapshot, session_backend

INSTALL = Path(__file__).resolve().parents[2] / "install.sh"
MODULES = (
    ("base", "Fenestra", "Оболочка, Qt, шрифты", "Shell, Qt, fonts"),
    ("pipewire", "PipeWire", "Звук и микшер", "Audio and mixer"),
    ("bluetooth", "Bluetooth", "Гарнитуры и устройства", "Headsets and devices"),
    ("network", "NetworkManager", "Wi-Fi и проводная сеть", "Wi-Fi and Ethernet"),
    ("wallpaper", "awww / swww", "Демон обоев без запуска", "Wallpaper daemon, no startup"),
    ("matugen", "Matugen", "Палитра из обоев", "Colors from wallpaper"),
    ("apps", "Kitty · Thunar · swayimg", "Только недостающие роли", "Only missing app roles"),
    ("greeter", "Greeter", "Экран входа и Polkit", "Login screen and Polkit"),
)
BG, ACTIVE, EDGE = "101623", "20364a", "3a4b64"
MINT, ICE, WHITE, MUTED, PEACH = "65e5ca", "a7baff", "eef3ff", "9dafc8", "ffbc94"
ESC = "\033["
SGR = re.compile(r"\033\[[0-9;]*m")


def color(value):
    return ";".join(str(c) for c in bytes.fromhex(value))


def paint(text, fg=WHITE, bg=BG, bold=False):
    return f"{ESC}{int(bold)};38;2;{color(fg)};48;2;{color(bg)}m{text}"


def clean(text):
    return "".join(ch if ch.isprintable() else "?" for ch in str(text))


def landscape(width, height):
    """Two pixels per cell. A view through four panes, drawn with terminal blocks."""
    sky = ("6678cf", "7787e0", "9492e3", "b19be1", "da9ec6", "f9aaa6", "ffbf92")
    def pixel(x, y):
        if x == width // 2 or y // 2 == height // 2:
            return BG
        u, v = x / width, y / (2 * height)
        if v > .80 + .08 * math.sin(7 * u):
            return "163751" if v < .92 else "112a42"
        if v > .56 + .48 * abs(u - .22) or v > .78 - .32 * u:
            return "285775" if u < .53 else "20747f"
        if v > .37 + .62 * abs(u - .28) or v > .42 + .48 * abs(u - .89):
            return "4f5c99"
        if (x - .72 * width) ** 2 + (y - .32 * height * 2) ** 2 < (.22 * height) ** 2:
            return "fff0c1"
        return sky[min(len(sky) - 1, int(v * 12))]

    for y in range(0, 2 * height, 2):
        line, previous = "", None
        for x in range(width):
            pair = pixel(x, y), pixel(x, y + 1)
            line += "▀" if pair == previous else paint("▀", *pair)
            previous = pair
        yield line


@contextmanager
def screen():
    saved = termios.tcgetattr(0)
    try:
        tty.setcbreak(0, termios.TCSANOW)
        print(f"{ESC}?1049h{ESC}?25l", end="", flush=True)
        yield
    finally:
        termios.tcsetattr(0, termios.TCSANOW, saved)
        print(f"\n{ESC}0m{ESC}?25h{ESC}?1049l", end="", flush=True)


def key():
    char = os.read(0, 1)
    if char == b"\x1b":
        seq = b""
        while len(seq) < 6 and select.select([0], [], [], .045)[0]:
            seq += os.read(0, 1)
            if seq[-1:] in b"ABCDHF~":
                break
        return {b"[A": "up", b"[B": "down", b"[C": "next", b"[D": "back", b"[5~": "pgup",
                b"[6~": "pgdn", b"[H": "home", b"[F": "end"}.get(seq, "back")
    if not char or char in (b"0", b"q", b"Q", b"\x04"):
        raise KeyboardInterrupt
    # Keep shortcuts on the same physical keys with the Russian layout active.
    if char in (b"\xd0", b"\xd1") and select.select([0], [], [], .045)[0]:
        letter = (char + os.read(0, 1)).decode("utf-8", "ignore").lower()
        if letter == "й":
            raise KeyboardInterrupt
        return {"ф": "a", "в": "d", "н": "y", "д": "y", "и": "back"}.get(letter, "")
    return {b"\r": "next", b"\n": "next", b"\t": "down", b"k": "up", b"j": "down",
            b"\x7f": "back", b"b": "back"}.get(char, char.decode("ascii", "ignore").lower())


class Wizard:
    def __init__(self, flags):
        self.flags = flags
        self.ru = (os.getenv("LC_ALL") or os.getenv("LANG", "")).lower().startswith("ru")
        self.target = target_dir()
        if "--target" in flags:
            self.target = Path(flags[flags.index("--target") + 1])
        self.backend = session_backend()
        if "--compositor" in flags:
            self.backend = flags[flags.index("--compositor") + 1]
        self.status = services()
        self.status["base"] = self.status["qs"]
        self.history = []
        for slot in sorted(self.target.parent.glob("fenestra-recovery-*"), reverse=True):
            if SLOT.fullmatch(slot.name):
                try:
                    inspect_snapshot(self.target, slot.name)
                    self.history.append(slot.name)
                except (ValueError, OSError):
                    pass
        self.existing = (self.target / "BarConfig.qml").is_file()
        self.mode = "update" if self.existing else "copy"
        self.modules = set() if self.existing else {"base"}
        self.options = set()
        self.positions = [int(not self.ru), 2 if self.existing else 0, 0, 0, 0]
        self.page = self.slot = 0

    def t(self, ru, en):
        return ru if self.ru else en

    def draw(self, title, caption, body, footer):
        t = self.t
        w, h = self.width, self.height
        right = self.backend.upper() + "   /   " + t("RU", "EN")
        brand = "▞▚  F E N E S T R A"
        sub = "  /  INSTALLER  2.1" if w >= 65 else "   2.1"
        head = paint(brand, MINT, bold=True) + paint(sub, MUTED)
        head += paint(right.rjust(w - len(brand + sub)), ICE, bold=True)
        step = (w - 4) // 5
        rail = paint(" ").join(paint("━" * step, MINT if i <= self.page else EDGE) for i in range(5))
        lines = [head, rail, "", paint(f"0{self.page+1}   ", MINT, bold=True) + paint(title, WHITE, bold=True),
                 paint(caption[:w], MUTED), ""]
        free = h - len(lines) - 3
        blank = max(0, (free - len(body)) // 2)
        lines += [""] * blank + body[:free] + [""] * max(0, free - len(body) - blank)
        lines += ["", paint("─" * w, EDGE), paint(footer[:w], ICE, bold=True)]
        frame = [paint("╭" + "─" * (w + 6) + "╮", EDGE)]
        for line in lines:
            extra = w - len(SGR.sub("", line))
            if extra < 0:
                line, extra = paint(SGR.sub("", line)[:w - 1] + "…", MUTED), 0
            frame.append(paint("│   ", EDGE) + line + paint(" " * extra + "   │", EDGE))
        frame.append(paint("╰" + "─" * (w + 6) + "╯", EDGE))
        print(f"{ESC}H{ESC}2J\n" + "\n".join(" " * self.margin + row + ESC + "0m" for row in frame),
              end="", flush=True)

    def geometry(self):
        cols, rows = os.get_terminal_size()
        self.width = min(94, cols - 10)
        self.height = min(33, rows - 4)
        self.margin = max(0, (cols - self.width - 10) // 2)
        if self.width < 50 or self.height < 18:
            raise SystemExit(self.t("Увеличьте терминал до 60×22 или используйте --plain.",
                                    "Resize to at least 60x22 or run with --plain."))

    def item(self, i, name, hint="", status="", checked=None, width=None):
        active = i == self.positions[self.page]
        bg = ACTIVE if active else BG
        mark = "  " if checked is None else ("[✓] " if checked else "[ ] ")
        prefix = (" › " if active else "   ") + mark
        w = (width or self.width) - len(prefix) - len(status) - 2
        n = min(26, w) if hint else w
        return (paint(prefix, MINT if active or checked else MUTED, bg, True)
                + paint(name[:n].ljust(n), WHITE if active else ICE, bg, active)
                + paint(hint[:w-n].ljust(w-n), MUTED, bg)
                + paint(status + "  ", PEACH if status == "sudo" else MINT, bg))

    def welcome(self):
        t = self.t
        art = self.width >= 76
        w = self.width - 40 if art else self.width
        lines = [paint(t("Ваш рабочий стол", "Your desktop"), WHITE, bold=True),
                 paint(t("в несколько шагов.", "in a few steps."), MINT, bold=True), "",
                 paint(t("Сначала выберите язык.", "Choose your language."), MUTED), "",
                 self.item(0, "Русский", status="RU", width=w),
                 self.item(1, "English", status="EN", width=w), "",
                 paint(t("До подтверждения изменений нет.", "Nothing changes before review."), MUTED)]
        if art:
            height = min(15, self.height - 9)
            lines = [""] * ((height - len(lines)) // 2) + lines
            lines += [""] * (height - len(lines))
            for i, row in enumerate(landscape(35, height)):
                lines[i] += paint(" " * (self.width - 35 - len(SGR.sub("", lines[i])))) + row
        self.draw(t("Добро пожаловать", "Welcome"),
                  t("Установка и обновление Fenestra", "Install or update Fenestra"), lines,
                  t("↑ ↓  Язык     Enter  Продолжить     Q  Выход", "↑ ↓  Language     Enter  Continue     Q  Quit"))
        return 2

    def choices(self):
        t = self.t
        page = self.page
        nav = t("↑ ↓ Выбор   Enter Далее   ← Назад   Q Выход", "↑ ↓ Move   Enter Next   ← Back   Q Quit")
        if page == 1:
            title = t("Способ установки", "Installation mode")
            caption = t("Найдена установка", "Installation found") if self.existing else t("Новая установка", "New installation")
            caption += "   ·   " + clean(self.target).replace(str(Path.home()), "~", 1)
            modes = [(t("Копия", "Copy"), t("Независимая конфигурация", "Independent configuration")),
                     (t("Ссылка", "Link"), t("Использовать файлы репозитория", "Use this checkout directly")),
                     (t("Обновление", "Update"), t("Сохранить настройки и снимок", "Keep settings and a snapshot")),
                     (t("Откат", "Rollback"), t("Вернуть сохранённую версию", "Restore a previous snapshot"))]
            rows = []
            for i, (name, hint) in enumerate(modes):
                rows += [self.item(i, name, hint, ("copy", "link", "update", "rollback")[i]), ""]
            if self.positions[1] == 3:
                rows.append(paint(("Space  " + self.history[self.slot]) if self.history else
                                  t("Нет доступных снимков", "No usable snapshots"), PEACH))
            else:
                rows.append(paint(t("Работающая оболочка не будет остановлена.", "Running shells are never stopped."), MUTED))
            count = 4
        else:
            nav = t("↑ ↓ Выбор   Space Вкл/выкл   Enter Далее   ← Назад   Q Выход",
                    "↑ ↓ Move   Space Toggle   Enter Next   ← Back   Q Quit")
            if self.width < len(nav):
                nav = t("↑↓  Space Выбор  Enter Далее  ← Назад  Q Выход", "↑↓  Space Toggle  Enter Next  ← Back  Q Quit")
            if page == 2:
                title = t("Модули", "Modules")
                caption = t("Устанавливаются только недостающие пакеты.", "Install only missing packages for selected features.")
                rows = []
                for i, (name, label, ru, en) in enumerate(MODULES):
                    state = {"running": t("активен", "running"), "installed": t("найден", "found")}.get(self.status.get(name), "")
                    rows.append(self.item(i, label, t(ru, en), "sudo" if name == "greeter" else state, name in self.modules))
                count = len(rows)
                if self.height >= 26:
                    rows = [part for row in rows for part in (row, "")][:-1]
                rows += ["", paint(t("Сервисы не переключаются. Обои останутся прежними.",
                                     "Services and the current wallpaper stay unchanged."), MINT)]
            else:
                title = t("Интеграции", "Integration")
                caption = t("Отдельные файлы для ручного подключения.", "Separate files for manual integration.")
                rows = [self.item(0, t("Композитор", "Compositor"), t("Space для выбора", "Space to change"), self.backend),
                        "", self.item(1, t("Сочетания клавиш", "Keybindings"), "IPC", checked="keybinds" in self.options),
                        "", self.item(2, t("Автозапуск", "Startup"), "qs", checked="integration" in self.options),
                        "", self.item(3, t("Запустить и проверить", "Start and verify"), "qs + IPC", checked="verify-launch" in self.options),
                        "", paint(t("Проверка оставит новую оболочку запущенной.", "Verification leaves the new shell running."), PEACH)]
                count = 4
        self.draw(title, caption, rows, nav)
        return count

    def preview(self):
        t = self.t
        command = [str(INSTALL), "--plain", *self.flags, "--" + self.mode]
        if self.mode == "rollback":
            command.append(self.history[self.slot])
        elif self.modules:
            command += ["--modules", ",".join(sorted(self.modules))]
        if self.backend != "unknown":
            command += ["--compositor", self.backend]
        command.extend("--" + option for option in sorted(self.options))
        self.command = command
        self.draw(t("Проверка", "Checking"), t("Чтение локальных данных…", "Reading local metadata…"),
                  [paint("$ " + clean(" ".join(command[1:]))[:self.width - 2], MINT)], "Ctrl+C")
        process = subprocess.run(command + ["--dry-run"], capture_output=True)
        self.digest = hashlib.sha256(process.stdout).hexdigest()
        self.blocked = process.returncode != 0
        self.preview_only = "--dry-run" in self.flags or "-n" in self.flags
        output = (process.stderr + process.stdout).decode("utf-8", "replace")
        self.report = [clean(line) for line in output.splitlines()]
        self.details = self.blocked
        self.positions[4] = 0

    def summary(self):
        t = self.t
        yield t("КОНФИГУРАЦИЯ", "CONFIGURATION"), ICE
        for line in self.report:
            short = line.partition(": ")[2].replace(str(Path.home()) + "/", "~/")
            if line.startswith("Config:"):
                yield "  " + short, WHITE
            elif line.startswith("Manifest:"):
                yield t("  Файлов в поставке: ", "  Release files: ") + short.split()[0], MUTED
            elif line.startswith(("CLI:", "Link:", "Exchange:", "Snippet:")):
                yield "  " + short, MUTED
            elif line.startswith("Greeter action:"):
                ru = short.replace("migrate ", "миграция ").replace("install", "установка").replace("update", "обновление")
                ru = ru.replace("already current (verify only)", "уже установлен, только проверка")
                yield "  Greeter · " + t(ru, short), PEACH
            elif line.startswith("Polkit path restricted"):
                yield t("  Проверка правила Polkit через sudo до записи.", "  Verify restricted Polkit rule via sudo before writing."), PEACH
            elif line.startswith("Undo:"):
                yield "  " + short, MINT
            elif line.startswith("Launch:"):
                yield t("  Запуск и проверка IPC: ", "  Start and check IPC: ") + short.partition(" |")[0], PEACH
        if self.mode in ("rollback", "update") or any(s.startswith("Exchange:") for s in self.report):
            yield t("  Перед обменом остановите Quickshell.", "  Stop Quickshell before exchange."), PEACH
        yield "", BG
        yield t("ПАКЕТЫ И ПРАВА", "PACKAGES AND PERMISSIONS"), ICE
        commands = [s[6:] for s in self.report if s.startswith("[dry] ")]
        for command in commands:
            yield "  $ " + command, PEACH
        if not commands:
            yield t("  Нет команд установки пакетов.", "  No package commands."), WHITE
        if "greeter" in self.modules and self.mode != "rollback":
            yield t("  sudo: Greeter + правило Polkit в /etc", "  sudo: Greeter + Polkit rule in /etc"), PEACH
        elif not commands:
            yield t("  Достаточно прав пользователя.", "  User permissions only."), MINT
        for line in self.report:
            if line.startswith(("Conflict", "Missing", "Manual only", "No pacman", "Existing Pulse", "Recovery only")):
                yield "  " + line, PEACH
        yield "", BG
        yield t("СЕРВИСЫ И СЕАНС", "SERVICES AND SESSION"), ICE
        yield t("  Без смены обоев, переключения служб и правок PAM.", "  No wallpaper changes, service switches or PAM edits."), WHITE
        if commands:
            yield t("  Проверьте транзакцию. Пакеты могут включать сокеты.", "  Review the transaction. Packages may enable sockets."), MUTED
        if "keybinds" in self.options or "integration" in self.options:
            yield t("  Подключите примеры вручную, проверив конфликты.", "  Check conflicts before merging snippets manually."), MUTED

    def review(self):
        t = self.t
        lines = []
        def details():
            for line in self.report:
                fg = PEACH if any(word in line for word in ("sudo", "Missing", "Conflict", "failed", "Invalid")) else (
                    MINT if line.startswith(("Config:", "Manifest:", "Undo:", "Snippet:", "[dry]")) else WHITE)
                yield line, fg
        for line, fg in details() if self.details else self.summary():
            lines.extend(paint(row, fg) for row in textwrap.wrap(line, self.width, subsequent_indent="   ",
                                                                break_on_hyphens=False) or [""])
        size = self.height - 9
        self.limit = max(0, len(lines) - size)
        i = min(self.limit, self.positions[4])
        self.positions[4] = i
        title = t("План изменений", "Review changes") if not self.blocked else t("Нужна проверка", "Action required")
        caption = f"{i+1}–{min(len(lines), i+size)} / {len(lines)}   ·   " + t("Пока ничего не изменено", "No changes yet")
        apply = "" if self.blocked or self.preview_only else t("A Применить   ", "A Apply   ")
        detail = t("D Сводка", "D Summary") if self.details else t("D Все файлы и команды", "D Files and commands")
        nav = apply + ("" if self.blocked else detail) + t("   ↑ ↓ PgUp PgDn Листать   ← Назад   Q Выход",
                                                            "   ↑ ↓ PgUp PgDn Scroll   ← Back   Q Quit")
        if len(nav) > self.width:
            nav = apply + t("D Детали   ↑ ↓   ← Назад   Q Выход", "D Details   ↑ ↓   ← Back   Q Quit")
        self.draw(title, caption, lines[i:i+size], nav)

    def authorize(self):
        t = self.t
        approvals = []
        for option, description in (
                ("greeter", t("Установить Greeter и правило Polkit через sudo?", "Install the greeter and Polkit rule with sudo?")),
                ("keybinds", t("Создать файл сочетаний клавиш?", "Create the separate keybindings file?")),
                ("integration", t("Создать файл автозапуска?", "Create the separate startup file?"))):
            if option not in self.options and not (option == "greeter" and "greeter" in self.modules and self.mode != "rollback"):
                continue
            self.draw(t("Отдельное разрешение", "Separate consent"), option, [paint(description, PEACH, bold=True)],
                      t("Y  Да    Любая другая клавиша  Назад", "Y  Yes    Any other key  Back"))
            if key() != "y":
                return None
            approvals.append("--confirm-" + option)
        return self.command + approvals + ["--yes"]

    def run(self):
        while True:
            self.geometry()
            page = self.page
            pos = self.positions[page]
            if page == 4:
                self.review()
                event = key()
                jump = self.height - 9
                delta = {"up": -1, "down": 1, "pgup": -jump, "pgdn": jump, " ": jump,
                         "home": -self.limit, "end": self.limit}.get(event, 0)
                self.positions[4] = max(0, min(self.limit, self.positions[4] + delta))
                if event == "back":
                    self.page -= 1
                if event == "d" and not self.blocked:
                    self.details = not self.details
                    self.positions[4] = 0
                if event == "a" and not self.blocked and not self.preview_only:
                    command = self.authorize()
                    if command:
                        return command
                continue
            count = self.welcome() if page == 0 else self.choices()
            event = key()
            if event in ("up", "down"):
                self.positions[page] = (pos + (1 if event == "down" else -1)) % count
                if page == 0:
                    self.ru = not self.ru
            elif event == "back":
                if page == 0:
                    raise KeyboardInterrupt
                self.page = 1 if self.mode == "rollback" and page == 3 else page - 1
            elif event == " ":
                if page == 1 and pos == 3 and self.history:
                    self.slot = (self.slot + 1) % len(self.history)
                elif page == 2:
                    self.modules ^= {MODULES[pos][0]}
                elif page == 3 and pos:
                    self.options ^= {("keybinds", "integration", "verify-launch")[pos - 1]}
                elif page == 3:
                    self.backend = "hyprland" if self.backend == "niri" else "niri"
            elif event == "next":
                if page == 1:
                    if pos == 3 and not self.history:
                        continue
                    self.mode = ("copy", "link", "update", "rollback")[pos]
                self.page = 3 if page == 1 and self.mode == "rollback" else page + 1
                if self.page == 4:
                    self.preview()


def main():
    def cancel(*_):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, cancel)
    signal.signal(signal.SIGHUP, cancel)
    ui = Wizard(sys.argv[1:])
    try:
        with screen():
            command = ui.run()
    except KeyboardInterrupt:
        print(ui.t("Отменено. Изменений нет.", "Cancelled. No changes."))
        return 0
    print(ui.t("Применяем подтверждённый план…", "Applying reviewed plan…"), flush=True)
    # Restore the normal terminal before sudo or a package manager can prompt.
    os.environ["FENESTRA_REVIEW_SHA"] = ui.digest
    os.environ["FENESTRA_TUI_LANG"] = ui.t("ru", "en")
    os.execv(command[0], command)


if __name__ == "__main__":
    sys.exit(main())
