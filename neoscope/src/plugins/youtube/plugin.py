"""YouTube Search plugin for neoscope.

Prefix-triggered (like Calculator's explicit mode): the query must
start with ``/yt`` or ``/youtube`` — plain queries never trigger it,
so it never clutters results or competes with the Google fallback.

Activation:
  - primary   (Enter):     open the YouTube results page in the
                           default browser
  - secondary (Alt+Enter): open it in a private/incognito window

See docs/plugin.md §9d.
"""

import configparser
import logging
import os
import shlex
import subprocess
from pathlib import Path
from urllib.parse import quote_plus

logger = logging.getLogger("neoscope.plugin.youtube")

DEFAULT_URL = "https://www.youtube.com/results?search_query={query}"
_PREFIXES = ("/yt ", "/youtube ", "/yt:", "/youtube:")
_LEGACY_PREFIXES = ("yt ", "youtube ", "yt:", "youtube:")

# Executable basename fragments -> private-mode flag.
_PRIVATE_FLAGS = (
    (("firefox", "librewolf", "zen", "waterfox"), "-private"),
    (("chromium", "chrome", "brave", "vivaldi", "edge"), "--incognito"),
)


def _strip_prefix(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    for prefix in _PREFIXES + _LEGACY_PREFIXES:
        if lowered.startswith(prefix):
            return q[len(prefix):].strip()
    return None


def search(query: str, ctx: dict) -> list[dict]:
    rest = _strip_prefix(query)
    if not rest:
        return []
    return [
        {
            "title": f'Search YouTube for "{rest}"',
            "subtitle": "youtube.com · Enter: open · Alt+Enter: private window",
            "icon": "youtube.svg",
            "payload": {"query": rest},
        }
    ]


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    query = str(payload.get("query", "")).strip()
    if not query:
        return
    options = ctx.get("options") or {}
    template = options.get("url", DEFAULT_URL) if isinstance(options, dict) else DEFAULT_URL
    url = template.format(query=quote_plus(query))
    _open(url, private=secondary)


def _open(url: str, private: bool = False) -> None:
    argv = _default_browser_argv()
    if private:
        flag = _private_flag(argv[0]) if argv else None
        if flag and argv:
            argv = [argv[0], flag, *argv[1:]]
        else:
            logger.warning(
                "Private mode unsupported for %s; opening normally",
                argv[0] if argv else "xdg-open",
            )
    if not argv:
        argv = ["xdg-open"]
    argv = [*argv, url]
    logger.info("Launching: %s", " ".join(shlex.quote(a) for a in argv))
    try:
        subprocess.Popen(
            argv,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError as exc:
        logger.warning("Failed to launch browser %r: %s", argv[0], exc)


def _private_flag(executable: str) -> str | None:
    name = Path(executable).name.lower()
    for fragments, flag in _PRIVATE_FLAGS:
        if any(fragment in name for fragment in fragments):
            return flag
    return None


def _default_browser_argv() -> list[str] | None:
    """Default browser argv (no %u tokens), or None to fall back to xdg-open."""
    browser_env = os.environ.get("BROWSER")
    if browser_env:
        try:
            argv = [tok for tok in shlex.split(browser_env) if "%" not in tok]
        except ValueError:
            argv = browser_env.split()
        if argv:
            return argv
    desktop_id = _default_web_browser_id()
    if desktop_id:
        desktop = _find_desktop_file(desktop_id)
        if desktop is not None:
            argv = _desktop_exec(desktop)
            if argv:
                return argv
    return None


def _default_web_browser_id() -> str | None:
    try:
        out = subprocess.run(
            ["xdg-settings", "get", "default-web-browser"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    desktop_id = out.stdout.strip()
    return desktop_id or None


def _app_dirs() -> list[Path]:
    data_home = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    data_dirs = [
        Path(p)
        for p in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
        if p
    ]
    return [*(d / "applications" for d in data_dirs), data_home / "applications"]


def _find_desktop_file(desktop_id: str) -> Path | None:
    for directory in reversed(_app_dirs()):
        candidate = directory / desktop_id
        if candidate.exists():
            return candidate
    return None


def _desktop_exec(path: Path) -> list[str]:
    cp = configparser.ConfigParser(interpolation=None)
    try:
        cp.read(path, encoding="utf-8")
    except (configparser.Error, OSError, UnicodeDecodeError):
        return []
    if "Desktop Entry" not in cp:
        return []
    entry = cp["Desktop Entry"]
    exec_cmd = entry.get("Exec", "")
    try:
        tokens = shlex.split(exec_cmd)
    except ValueError:
        tokens = exec_cmd.split()
    return [tok for tok in tokens if "%" not in tok]
