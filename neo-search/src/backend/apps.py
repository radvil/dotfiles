"""Index of launchable applications from XDG ``.desktop`` files."""

import configparser
import glob
import os
import shlex
from pathlib import Path


def _app_dirs() -> list[Path]:
    data_home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    data_dirs = [
        Path(p)
        for p in os.environ.get(
            "XDG_DATA_DIRS", "/usr/local/share:/usr/share"
        ).split(":")
        if p
    ]
    # User-local last so it wins on duplicate names (previous behaviour).
    return [*(d / "applications" for d in data_dirs), data_home / "applications"]


def load_desktop_apps() -> list[dict]:
    dirs = _app_dirs()
    apps = {}
    for d in dirs:
        if not d.exists():
            continue
        for p in glob.glob(str(d / "**/*.desktop"), recursive=True):
            cp = configparser.ConfigParser(interpolation=None)
            try:
                cp.read(p, encoding="utf-8")
            except (configparser.Error, OSError, UnicodeDecodeError):
                continue
            if "Desktop Entry" not in cp:
                continue
            entry = cp["Desktop Entry"]
            if entry.get("NoDisplay", "false").lower() == "true":
                continue
            if entry.get("Type", "Application") != "Application":
                continue
            name = entry.get("Name")
            exec_cmd = entry.get("Exec", "")
            if not name or not exec_cmd:
                continue
            # Parse Exec quoting properly (e.g. --opt="a b"), drop %field codes.
            try:
                tokens = shlex.split(exec_cmd)
            except ValueError:
                tokens = exec_cmd.split()
            cleaned = shlex.join(tok for tok in tokens if not tok.startswith("%"))
            apps[name] = {
                "name": name,
                "exec": cleaned,
                "icon": entry.get("Icon", "application-x-executable"),
            }
    return sorted(apps.values(), key=lambda x: x["name"].lower())
