"""Clipboard history plugin for neoscope (via cliphist).

Reads history from the external ``cliphist`` store — this plugin
builds/runs no watcher of its own. Optional dependency: without
``cliphist`` on PATH the plugin is dormant (search returns []).

Trigger: ``clip``/``cp`` (recent entries) or ``clip <words>`` /
``cp <words>`` (filtered, case-insensitive substring per word,
newest first). Text entries only; binary/image entries are skipped.

Activation: Enter copies the full entry back to the clipboard
(``cliphist decode`` → ``wl-copy``/``xclip``/``xsel``); Alt+Enter
copies the preview line. ``clear_cache()`` runs ``cliphist wipe``
(total history wipe) and returns the DB size freed.

See docs/plugin.md §9g.
"""

import logging
import os
import shutil
import subprocess
import time
from pathlib import Path

logger = logging.getLogger("neoscope.plugin.clipboard")

_LIMIT = 12
_LIST_TTL_SECONDS = 0.5

_LIST_CACHE: list[tuple[int, str]] = []
_LIST_AT = 0.0
_WARNED_MISSING = False


def _cliphist() -> str | None:
    global _WARNED_MISSING
    binary = shutil.which("cliphist")
    if not binary and not _WARNED_MISSING:
        _WARNED_MISSING = True
        logger.warning(
            "cliphist not found on PATH; clipboard plugin dormant "
            "(install cliphist and enable cliphist-paste.service)"
        )
    return binary


def _list_entries() -> list[tuple[int, str]]:
    global _LIST_CACHE, _LIST_AT
    now = time.time()
    if _LIST_CACHE and now - _LIST_AT < _LIST_TTL_SECONDS:
        return _LIST_CACHE
    binary = _cliphist()
    if not binary:
        return []
    try:
        out = subprocess.run(
            [binary, "list"],
            capture_output=True,
            text=True,
            errors="replace",
            timeout=3,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        logger.warning("cliphist list failed: %s", exc)
        return _LIST_CACHE
    entries: list[tuple[int, str]] = []
    for line in out.stdout.splitlines():
        entry_id, sep, preview = line.partition("\t")
        if not sep or not preview.strip():
            continue
        if preview.startswith("[[ binary data"):
            continue
        try:
            entries.append((int(entry_id), preview.strip()))
        except ValueError:
            continue
    _LIST_CACHE = entries
    _LIST_AT = now
    return entries


def _extract(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    if lowered in ("clip", "cp"):
        return ""
    if lowered.startswith("clip "):
        return q[5:].strip()
    if lowered.startswith("cp "):
        return q[3:].strip()
    return None


def search(query: str, ctx: dict) -> list[dict]:
    rest = _extract(query)
    if rest is None:
        return []
    terms = rest.lower().split()
    results = []
    for entry_id, preview in _list_entries():
        if terms and not all(term in preview.lower() for term in terms):
            continue
        results.append(
            {
                "title": preview,
                "subtitle": "Clipboard · Enter: copy entry · Alt+Enter: copy preview · Ctrl+D: delete",
                "icon": "clipboard.svg",
                "payload": {"id": entry_id, "preview": preview},
            }
        )
        if len(results) >= _LIMIT:
            break
    return results


def _copy_bytes(data: bytes) -> bool:
    tools: list[list[str]] = []
    if os.environ.get("WAYLAND_DISPLAY"):
        tools.append(["wl-copy"])
    tools += [["xclip", "-selection", "clipboard"], ["xsel", "--clipboard", "--input"]]
    for tool in tools:
        binary = shutil.which(tool[0])
        if not binary:
            continue
        try:
            subprocess.run(
                [binary, *tool[1:]], input=data, timeout=3, check=False
            )
            return True
        except (OSError, subprocess.TimeoutExpired) as exc:
            logger.warning("Clipboard tool %s failed: %s", tool[0], exc)
    logger.warning("No clipboard tool found (install wl-clipboard or xclip)")
    return False


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    if secondary:
        preview = str(payload.get("preview", "")).strip()
        if preview:
            _copy_bytes(preview.encode())
        return
    binary = _cliphist()
    entry_id = payload.get("id")
    if not isinstance(entry_id, int) or isinstance(entry_id, bool):
        return
    if not binary:
        return
    try:
        decoded = subprocess.run(
            [binary, "decode", str(entry_id)],
            capture_output=True,
            timeout=5,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        logger.warning("cliphist decode failed: %s", exc)
        return
    if decoded.returncode == 0 and decoded.stdout:
        _copy_bytes(decoded.stdout)
        logger.info("Copied clipboard entry #%d to clipboard", entry_id)


def handle_action(action: str, payload: dict, ctx: dict) -> bool:
    """Plugin keybinding hook (see plugin.json "keybindings")."""
    if action != "delete":
        return False
    entry_id = payload.get("id")
    if not isinstance(entry_id, int) or isinstance(entry_id, bool):
        return False
    binary = _cliphist()
    if not binary:
        return False
    try:
        # cliphist delete reads the entry id from stdin (an id
        # argument is silently ignored and exits 0).
        result = subprocess.run(
            [binary, "delete"],
            input=f"{entry_id}\n".encode(),
            timeout=3,
            check=False,
            capture_output=True,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        logger.warning("cliphist delete failed: %s", exc)
        return False
    if result.returncode != 0:
        logger.warning(
            "cliphist delete #%d failed (rc=%d)", entry_id, result.returncode
        )
        return False
    global _LIST_CACHE, _LIST_AT
    _LIST_CACHE = []
    _LIST_AT = 0.0
    logger.info("Deleted clipboard entry #%d", entry_id)
    return True


def preview(payload: dict, ctx: dict) -> dict:
    """Declarative preview for the selected clipboard entry."""
    entry_id = payload.get("id")
    body = str(payload.get("preview", ""))
    if isinstance(entry_id, int) and not isinstance(entry_id, bool):
        binary = _cliphist()
        if binary:
            try:
                decoded = subprocess.run(
                    [binary, "decode", str(entry_id)],
                    capture_output=True,
                    timeout=2,
                    check=False,
                )
                if decoded.returncode == 0 and decoded.stdout:
                    text = decoded.stdout.decode("utf-8", errors="replace")
                    if len(text) > 2000:
                        text = text[:2000] + "\n…"
                    body = text
            except (OSError, subprocess.TimeoutExpired):
                pass
    kv = []
    if isinstance(entry_id, int) and not isinstance(entry_id, bool):
        kv.append({"k": "ID", "v": str(entry_id)})
    kv.append({"k": "Chars", "v": str(len(body))})
    return {"title": "Clipboard entry", "body": body, "kv": kv}


def clear_cache() -> int:
    """Wipe cliphist history; return DB bytes freed."""
    global _LIST_CACHE, _LIST_AT
    db_path = (
        Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
        / "cliphist"
        / "db"
    )
    try:
        size = db_path.stat().st_size if db_path.exists() else 0
    except OSError:
        size = 0
    binary = _cliphist()
    if binary:
        try:
            subprocess.run([binary, "wipe"], timeout=5, check=False)
        except (OSError, subprocess.TimeoutExpired) as exc:
            logger.warning("cliphist wipe failed: %s", exc)
    _LIST_CACHE = []
    _LIST_AT = 0.0
    return size
