"""Window switcher plugin for neoscope.

Lists and focuses open windows through KWin's ``WindowsRunner``
(org.kde.krunner1 on /WindowsRunner), called with ``busctl`` so no
Qt/D-Bus library is needed in this plugin:

  - Match(query) -> a(sssida{sv})  (empty query = all windows)
  - Run(matchId, actionId)        ("" = default action = activate)
  - Actions()                    (empty here, so "" is the default)

Trigger: ``/w`` (or ``/win``/``/window``; legacy ``win``/``w/``) list all,
or ``/w <words>`` filtered. Enter focuses the selected window. KDE Plasma only: without KWin on the
bus the plugin yields no results (dormant). See docs/plugin.md §9h.
"""

import json
import logging
import shutil
import subprocess

logger = logging.getLogger("neoscope.plugin.window")

_LIMIT = 8
_CACHE_TTL_SECONDS = 0.5
_CACHE: dict[str, tuple[float, list[list]]] = {}
_WARNED = False


def _busctl() -> str | None:
    global _WARNED
    binary = shutil.which("busctl")
    if not binary and not _WARNED:
        _WARNED = True
        logger.warning("busctl not found; window plugin dormant")
    return binary


def _extract(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    if lowered in ("/w", "/win", "/window", "win", "window", "w/"):
        return ""
    for prefix in ("/w ", "/win ", "/window ", "win ", "window ", "win:", "window:", "w/"):
        if lowered.startswith(prefix):
            return q[len(prefix):].strip()
    return None


def _match(query: str) -> list[list]:
    """Return KWin WindowsRunner matches: [id, text, icon, type, relevance, props]."""
    import time

    cached = _CACHE.get(query)
    now = time.time()
    if cached and now - cached[0] < _CACHE_TTL_SECONDS:
        return cached[1]
    binary = _busctl()
    if not binary:
        return []
    try:
        out = subprocess.run(
            [
                binary, "--user", "--json=short", "call",
                "org.kde.KWin", "/WindowsRunner", "org.kde.krunner1",
                "Match", "s", query,
            ],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        logger.warning("KWin WindowsRunner query failed: %s", exc)
        return []
    if out.returncode != 0:
        return []
    try:
        payload = json.loads(out.stdout or "{}")
        entries = payload["data"][0]
    except (json.JSONDecodeError, KeyError, IndexError, TypeError):
        return []
    matches = [e for e in entries if isinstance(e, list) and len(e) >= 2 and str(e[1]).strip()]
    _CACHE[query] = (now, matches)
    return matches


def search(query: str, ctx: dict) -> list[dict]:
    rest = _extract(query)
    if rest is None:
        return []
    options = ctx.get("options") or {}
    try:
        limit = max(1, int(options.get("limit", _LIMIT)))
    except (TypeError, ValueError):
        limit = _LIMIT
    results = []
    for entry in _match(rest)[:limit]:
        match_id, text = str(entry[0]), str(entry[1])
        title, _, app = text.rpartition(" - ")
        if not title:
            title, app = text, ""
        results.append(
            {
                "title": title,
                "subtitle": f"{app + ' · ' if app else ''}Window · Enter: focus",
                "icon": "window.svg",
                "payload": {"id": match_id},
            }
        )
    return results


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    match_id = str(payload.get("id", ""))
    if not match_id:
        return
    binary = _busctl()
    if not binary:
        return
    try:
        subprocess.run(
            [
                binary, "--user", "call",
                "org.kde.KWin", "/WindowsRunner", "org.kde.krunner1",
                "Run", "ss", match_id, "",
            ],
            capture_output=True,
            timeout=3,
            check=False,
        )
        logger.info("Activated window %s", match_id)
    except (OSError, subprocess.TimeoutExpired) as exc:
        logger.warning("Failed to activate window: %s", exc)


def clear_cache() -> int:
    global _CACHE
    _CACHE = {}
    return 0
