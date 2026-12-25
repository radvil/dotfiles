"""Index of launchable applications from XDG ``.desktop`` files."""

import configparser
import glob
import os
import re
import shlex
import shutil
from pathlib import Path

_FIELD_CODE = re.compile(r"%[fFuUdDnNiickvm]")


def _binary_exists(token: str) -> bool:
    if "/" in token:
        return Path(token).exists()
    return shutil.which(token) is not None


def _exec_binary(tokens: list[str]) -> str | None:
    """Binary token of a cleaned Exec line, skipping a leading `env`."""
    i = 0
    if tokens and Path(tokens[0]).name == "env":
        i = 1
        while i < len(tokens) and (tokens[i] == "-i" or "=" in tokens[i]):
            i += 1
    return tokens[i] if i < len(tokens) else None


def _clean_exec_tokens(tokens: list[str]) -> list[str]:
    """Drop desktop-entry field codes and Flatpak forwarding markers."""
    cleaned = []
    for tok in tokens:
        if tok in ("@@", "@@u") or tok.startswith("%") or _FIELD_CODE.search(tok):
            continue
        cleaned.append(tok)
    return cleaned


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
            # Honor TryExec: a stale .desktop (e.g. a removed AppImage) whose
            # binary is gone must not shadow a working entry of the same name.
            try_exec = entry.get("TryExec", "").strip()
            if try_exec and not _binary_exists(try_exec):
                continue
            # Parse Exec quoting properly (e.g. --opt="a b"), drop field
            # codes (%f/%U/...) and Flatpak @@ forwarding markers.
            try:
                tokens = shlex.split(exec_cmd)
            except ValueError:
                tokens = exec_cmd.split()
            cleaned_tokens = _clean_exec_tokens(tokens)
            if not cleaned_tokens:
                continue
            binary = _exec_binary(cleaned_tokens)
            if binary is None or not _binary_exists(binary):
                continue
            cleaned = shlex.join(cleaned_tokens)
            apps[name] = {
                "name": name,
                "exec": cleaned,
                "icon": entry.get("Icon", "application-x-executable"),
            }
    return sorted(apps.values(), key=lambda x: x["name"].lower())
