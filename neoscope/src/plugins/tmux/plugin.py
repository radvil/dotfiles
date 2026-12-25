"""Tmux sessions plugin for neoscope.

Trigger (command-style): ``/tmux`` / ``/mx`` (list sessions),
``/tmux <words>`` (filter by session name); bare ``tmux``/``mx`` are
kept as aliases.

Activation (the daemon has no ``$TMUX``, so client context is
resolved through the server's client list):
  - Enter     switch the most recently active attached client to the
              session (``switch-client -c <tty>``); attach in a
              terminal when no client is attached
  - Alt+Enter always attach in a new terminal window
  - Ctrl+D    (manifest ``keybindings``) kills the selected session;
              attached sessions are refused.

Dormant when ``tmux`` is missing or no server is running.
See docs/plugin.md §9j.
"""

import logging
import os
import shlex
import shutil
import subprocess
import time

logger = logging.getLogger("neoscope.plugin.tmux")

_LIMIT = 8
_CACHE_TTL_SECONDS = 0.5
_CACHE: tuple[float, list[dict]] | None = None
_WARNED = False
_LIST_FORMAT = (
    "#{session_name}\t#{session_windows}\t#{session_attached}\t#{session_activity}"
)


def _tmux() -> str | None:
    global _WARNED
    binary = shutil.which("tmux")
    if not binary and not _WARNED:
        _WARNED = True
        logger.warning("tmux not found; tmux plugin dormant")
    return binary


def _run(argv: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        argv, capture_output=True, text=True, timeout=3, check=False
    )


def _invalidate() -> None:
    global _CACHE
    _CACHE = None


def _age(epoch: float) -> str:
    seconds = max(0, int(time.time() - epoch))
    if seconds < 60:
        return f"{seconds}s ago"
    if seconds < 3600:
        return f"{seconds // 60}m ago"
    if seconds < 86400:
        return f"{seconds // 3600}h ago"
    return f"{seconds // 86400}d ago"


def _sessions() -> list[dict]:
    global _CACHE
    now = time.time()
    if _CACHE is not None and now - _CACHE[0] < _CACHE_TTL_SECONDS:
        return _CACHE[1]
    binary = _tmux()
    if not binary:
        return []
    out = _run([binary, "list-sessions", "-F", _LIST_FORMAT])
    if out.returncode != 0:
        # No server running (or no sessions): nothing to offer.
        _CACHE = (now, [])
        return []
    sessions = []
    for line in out.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) < 4:
            continue
        name, windows, attached, activity = parts[:4]
        try:
            activity_epoch = float(activity)
        except ValueError:
            activity_epoch = 0.0
        sessions.append(
            {
                "name": name,
                "windows": windows,
                "attached": attached not in ("", "0"),
                "activity": f"last active {_age(activity_epoch)}" if activity_epoch else "",
            }
        )
    _CACHE = (now, sessions)
    return sessions


def _extract(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    if lowered in ("/tmux", "/mx", "tmux", "mx"):
        return ""
    for prefix in ("/tmux ", "/mx ", "/tmux:", "/mx:", "tmux ", "mx ", "tmux:", "mx:"):
        if lowered.startswith(prefix):
            return q[len(prefix):].strip()
    return None


def search(query: str, ctx: dict) -> list[dict]:
    rest = _extract(query)
    if rest is None:
        return []
    options = ctx.get("options") or {}
    try:
        limit = max(1, int(options.get("limit", _LIMIT)))
    except (TypeError, ValueError):
        limit = _LIMIT
    terms = rest.lower().split()
    results = []
    for session in _sessions():
        if terms and not all(term in session["name"].lower() for term in terms):
            continue
        flags = " · ".join(
            part
            for part in (
                f"{session['windows']} windows",
                "attached" if session["attached"] else "",
                session["activity"],
            )
            if part
        )
        results.append(
            {
                "title": session["name"],
                "subtitle": f"{flags} · Enter: switch/attach · Alt+Enter: new terminal · Ctrl+D: kill",
                "icon": "tmux.svg",
                "badge": "attached" if session["attached"] else None,
                "payload": {
                    "name": session["name"],
                    "windows": session["windows"],
                    "attached": session["attached"],
                    "activity": session["activity"],
                },
            }
        )
        if len(results) >= limit:
            break
    return results


def preview(payload: dict, ctx: dict) -> dict:
    """Declarative preview for the selected tmux session."""
    name = str(payload.get("name", ""))
    session = None
    for s in _sessions():
        if s.get("name") == name:
            session = s
            break
    if session is None:
        session = payload
    return {
        "title": f"tmux: {name}",
        "kv": [
            {"k": "Session", "v": name},
            {"k": "Windows", "v": str(session.get("windows", ""))},
            {"k": "Attached", "v": "yes" if session.get("attached") else "no"},
            {"k": "Last activity", "v": str(session.get("activity", ""))},
        ],
    }


def _terminal_attach_argv(name: str) -> list[str] | None:
    kitty = shutil.which("kitty")
    if kitty:
        return [kitty, "tmux", "attach", "-t", name]
    terminal = os.environ.get("TERMINAL")
    if terminal:
        try:
            base = shlex.split(terminal)
        except ValueError:
            base = terminal.split()
        if base:
            return [*base, "-e", "tmux", "attach", "-t", name]
    if shutil.which("xdg-terminal-exec"):
        return ["xdg-terminal-exec", "tmux", "attach", "-t", name]
    return None


def _switch_most_recent_client(binary: str, name: str) -> bool:
    out = _run([binary, "list-clients", "-F", "#{client_name}\t#{client_activity}"])
    if out.returncode != 0 or not out.stdout.strip():
        return False
    clients = []
    for line in out.stdout.splitlines():
        tty, _, activity = line.partition("\t")
        if tty:
            try:
                clients.append((float(activity), tty))
            except ValueError:
                clients.append((0.0, tty))
    if not clients:
        return False
    tty = max(clients)[1]
    switched = _run([binary, "switch-client", "-c", tty, "-t", name])
    if switched.returncode == 0:
        logger.info("Switched tmux client %s to %s", tty, name)
        return True
    return False


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    name = str(payload.get("name", ""))
    if not name:
        return
    binary = _tmux()
    if not binary:
        return
    if not secondary and _switch_most_recent_client(binary, name):
        return
    argv = _terminal_attach_argv(name)
    if argv is None:
        logger.warning("No terminal found to attach tmux session %s", name)
        return
    try:
        subprocess.Popen(
            argv,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        logger.info("Attached tmux session %s in a new terminal", name)
    except OSError as exc:
        logger.warning("Failed to attach tmux session: %s", exc)


def handle_action(action: str, payload: dict, ctx: dict) -> bool:
    if action != "delete":
        return False
    name = str(payload.get("name", ""))
    binary = _tmux()
    if not name or not binary:
        return False
    # Refuse sessions with an attached client (could be your own shell).
    clients = _run([binary, "list-clients", "-F", "#{client_session}"])
    if clients.returncode == 0 and name in clients.stdout.split():
        logger.warning("Refusing to kill attached tmux session %s", name)
        return False
    out = _run([binary, "kill-session", "-t", name])
    if out.returncode != 0:
        logger.warning("kill-session failed for %s: %s", name, out.stderr.strip())
        return False
    _invalidate()
    logger.info("Killed tmux session %s", name)
    return True


def clear_cache() -> int:
    _invalidate()
    return 0
