#!/usr/bin/env python3
"""First-run setup in the terminal: pick a style, a bar layout and the dock.

Writes ui-style.json, bar-config.json and dock-config.json into the config folder
through the same sanitizer as settings backups, so the values are always valid.
Existing files are never overwritten unless you pass --force.

Usage:
    python3 tools/first-run.py            # from the config folder or the repo's shell/
    python3 tools/first-run.py --force    # replace existing style/bar/dock settings
"""
import importlib.util
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

STYLES = ("glass", "classic", "material")
BAR_STYLES = ("islands", "dynamic", "monolithic", "full")
EDGES = ("bottom", "left", "right", "top")
TARGET_FILES = ("ui-style.json", "bar-config.json", "dock-config.json")


def _load(name, filename):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, filename))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


sb = _load("settings_backup", "settings-backup.py")

PROMPTS = {
    "style": ("Стиль интерфейса", STYLES, "glass",
              "glass — стекло поверх размытия Niri; classic — плоский; material — Material UI с цветами палитры"),
    "bar": ("Стиль бара", BAR_STYLES, "islands",
            "islands — отдельные острова; dynamic — растёт по центру; monolithic — одна панель; full — на всю ширину"),
    "dock": ("Включить док", ("yes", "no"), "no", None),
    "edge": ("Край экрана для дока", EDGES, "bottom", None),
    "bar_edge": ("Край экрана для статус-бара", EDGES, "top", None),
}


def ask_choice(label, options, default, hint, input_fn, out):
    """Ask until the answer is one of `options`. Empty input or EOF gives `default`."""
    if hint:
        out(hint)
    shown = "/".join(o if o != default else "[%s]" % o for o in options)
    while True:
        try:
            raw = input_fn("%s (%s): " % (label, shown))
        except EOFError:
            return default
        answer = (raw or "").strip().lower()
        if answer == "":
            return default
        if answer in options:
            return answer
        out("Нужно одно из: " + ", ".join(options))


def existing_files(config_dir):
    return [name for name in TARGET_FILES if os.path.exists(os.path.join(config_dir, name))]


def build_configs(answers, repo):
    """Return {filename: dict} with sanitized contents, ready to write."""
    style = answers["style"]
    bar = answers["bar"]
    dock_on = answers["dock"] == "yes"
    edge = answers["edge"]
    return {
        "ui-style.json": sb.sanitize(
            "ui-style.json",
            {"uiStyle": style, "uiStyleVersion": sb.UI_STYLE_VERSION},
            sb.load_defaults(repo, "ui-style.json")),
        "bar-config.json": sb.sanitize(
            "bar-config.json",
            {"style": bar, "position": answers.get("bar_edge", "top"), "configVersion": sb.BAR_CONFIG_VERSION},
            sb.load_defaults(repo, "bar-config.json")),
        "dock-config.json": sb.sanitize(
            "dock-config.json",
            {"enabled": dock_on, "position": edge, "configVersion": 1},
            sb.load_defaults(repo, "dock-config.json")),
    }


def write_configs(config_dir, configs):
    os.makedirs(config_dir, exist_ok=True)
    for name, obj in configs.items():
        dst = os.path.join(config_dir, name)
        tmp = dst + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(obj, f, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp, dst)


def run(config_dir, repo, force=False, input_fn=input, out=print):
    """Run the wizard. Returns 0 on success, 3 if existing settings were kept."""
    found = existing_files(config_dir)
    if found and not force:
        out("Уже есть настройки: " + ", ".join(found))
        out("Запустите с --force, чтобы заменить их.")
        return 3
    answers = {}
    for key in ("style", "bar", "dock"):
        label, options, default, hint = PROMPTS[key]
        answers[key] = ask_choice(label, options, default, hint, input_fn, out)
    if answers["dock"] == "yes":
        label, options, default, hint = PROMPTS["edge"]
        answers["edge"] = ask_choice(label, options, default, hint, input_fn, out)
    else:
        answers["edge"] = PROMPTS["edge"][2]
    label, options, default, hint = PROMPTS["bar_edge"]
    answers["bar_edge"] = ask_choice(label, options, default, hint, input_fn, out)
    configs = build_configs(answers, repo)
    write_configs(config_dir, configs)
    out("Готово: " + ", ".join(configs) + " записаны в " + config_dir)
    return 0


def main(argv):
    force = "--force" in argv
    if any(a not in ("--force", "-h", "--help") for a in argv):
        print(__doc__.strip(), file=sys.stderr)
        return 1
    if "-h" in argv or "--help" in argv:
        print(__doc__.strip())
        return 0
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return run(os.path.join(base, "quickshell"), os.path.dirname(HERE), force=force)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
