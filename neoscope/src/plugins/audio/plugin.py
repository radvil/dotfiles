"""Audio sink plugin for neoscope.

Switch the default audio output device.

Trigger (command-style): ``/sink`` / ``/audio`` (list all),
``/sink <words>`` (filter by description or device name). Legacy
bare ``sink``/``audio`` forms still work. Enter switches the default
sink and moves playing streams onto it; Alt+Enter switches the
default only; Ctrl+D (manifest ``keybindings``) toggles mute for the
selected sink.

Data: ``pactl -f json list sinks`` (PipeWire/PulseAudio), falling back
to ``wpctl status`` parsing (wireplumber). ``pactl get-default-sink``
marks the current device. Dormant (no results, one warning) when
neither tool exists. See docs/plugin.md §9i.
"""

import json
import logging
import re
import shutil
import subprocess
import time

logger = logging.getLogger("neoscope.plugin.audio")

_LIMIT = 8
_CACHE_TTL_SECONDS = 0.5
_CACHE: tuple[float, list[dict], str] | None = None
_WARNED = False


def _pactl() -> str | None:
    return shutil.which("pactl")


def _wpctl() -> str | None:
    return shutil.which("wpctl")


def _run(argv: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(
        argv, capture_output=True, text=True, timeout=3, check=False
    )


def _invalidate() -> None:
    global _CACHE
    _CACHE = None


def _volume_percent(volume: object) -> str:
    if isinstance(volume, dict):
        for channel in volume.values():
            if isinstance(channel, dict) and "value_percent" in channel:
                return str(channel["value_percent"])
    return "?"


def _list_sinks_pactl() -> list[dict]:
    binary = _pactl()
    if not binary:
        return []
    out = _run([binary, "-f", "json", "list", "sinks"])
    sinks: list[dict] = []
    if out.returncode == 0 and out.stdout.strip():
        try:
            for entry in json.loads(out.stdout):
                if not isinstance(entry, dict) or not entry.get("name"):
                    continue
                sinks.append(
                    {
                        "id": entry.get("index"),
                        "name": str(entry["name"]),
                        "title": str(entry.get("description") or entry["name"]),
                        "state": str(entry.get("state", "")).lower(),
                        "mute": bool(entry.get("mute", False)),
                        "volume": _volume_percent(entry.get("volume")),
                        "tool": "pactl",
                    }
                )
        except (json.JSONDecodeError, TypeError) as exc:
            logger.warning("Failed to parse pactl JSON: %s", exc)
    if sinks:
        return sinks
    # Older pactl without JSON support: names only.
    out = _run([binary, "list", "short", "sinks"])
    if out.returncode != 0:
        return []
    for line in out.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            sinks.append(
                {
                    "id": parts[0],
                    "name": parts[1],
                    "title": parts[1],
                    "state": parts[-1].lower() if len(parts) > 4 else "",
                    "mute": False,
                    "volume": "?",
                    "tool": "pactl",
                }
            )
    return sinks


def _list_sinks_wpctl() -> list[dict]:
    binary = _wpctl()
    if not binary:
        return []
    out = _run([binary, "status"])
    if out.returncode != 0:
        return []
    sinks: list[dict] = []
    in_sinks = False
    row = re.compile(r"^\s*[│|]?\s*(\*)?\s*(\d+)\.\s+(.*?)(?:\s*\[vol:.*?\])?\s*$")
    for line in out.stdout.splitlines():
        if re.search(r"\bSinks:", line):
            in_sinks = True
            continue
        if in_sinks and re.match(r"^\s*[├└]", line):
            break
        if not in_sinks:
            continue
        m = row.match(line)
        if m:
            is_default, sink_id, title = m.group(1), m.group(2), m.group(3)
            vol = re.search(r"\[vol:\s*([\d.]+)\]", line)
            sinks.append(
                {
                    "id": sink_id,
                    "name": title,
                    "title": title,
                    "state": "default" if is_default else "",
                    "mute": False,
                    "volume": f"{round(float(vol.group(1)) * 100)}%" if vol else "?",
                    "tool": "wpctl",
                }
            )
    return sinks


def _list_sinks() -> tuple[list[dict], str]:
    """Return (sinks, default identifier), cached briefly."""
    global _CACHE, _WARNED
    now = time.time()
    if _CACHE is not None and now - _CACHE[0] < _CACHE_TTL_SECONDS:
        return _CACHE[1], _CACHE[2]
    sinks = _list_sinks_pactl()
    default = ""
    if sinks and sinks[0]["tool"] == "pactl":
        binary = _pactl()
        out = _run([binary, "get-default-sink"]) if binary else None
        if out is not None and out.returncode == 0:
            default = out.stdout.strip()
    else:
        sinks = _list_sinks_wpctl()
        for sink in sinks:
            if sink["state"] == "default":
                default = str(sink["id"])
                break
    if not sinks and not _WARNED and not _pactl() and not _wpctl():
        _WARNED = True
        logger.warning("Neither pactl nor wpctl found; audio plugin dormant")
    _CACHE = (now, sinks, default)
    return sinks, default


def _extract(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    if lowered in ("sink", "audio", "/sink", "/audio"):
        return ""
    # "/sink" is the documented command form; bare words kept for
    # backward compatibility during the transition.
    for prefix in (
        "/sink ", "/audio ", "/sink:", "/audio:",
        "sink ", "audio ", "sink:", "audio:",
    ):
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
    sinks, default = _list_sinks()
    # Current device first, then the rest in tool order.
    ordered = sorted(sinks, key=lambda s: str(s["name"]) != default)
    results = []
    for sink in ordered:
        haystack = f"{sink['title']} {sink['name']}".lower()
        if terms and not all(term in haystack for term in terms):
            continue
        is_default = str(sink["name"]) == default or str(sink["id"]) == default
        marker = "● default · " if is_default else ""
        flags = " · ".join(
            part
            for part in (
                sink["state"],
                f"vol {sink['volume']}",
                "muted" if sink["mute"] else "",
            )
            if part
        )
        badge = "default" if is_default else ("muted" if sink["mute"] else None)
        results.append(
            {
                "title": sink["title"],
                "subtitle": f"{marker}{flags} · Enter: switch · Alt+Enter: switch only · Ctrl+D: mute",
                "icon": "audio.svg",
                "badge": badge,
                "payload": {
                    "id": sink["id"],
                    "name": sink["name"],
                    "tool": sink["tool"],
                },
            }
        )
        if len(results) >= limit:
            break
    return results


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    tool = str(payload.get("tool", ""))
    name = str(payload.get("name", ""))
    sink_id = str(payload.get("id", ""))
    if tool == "pactl" and name:
        binary = _pactl()
        if not binary:
            return
        _run([binary, "set-default-sink", name])
        if not secondary:
            # Keep playing audio on the new device.
            inputs = _run([binary, "list", "short", "sink-inputs"])
            if inputs.returncode == 0:
                for line in inputs.stdout.splitlines():
                    input_id = line.split("\t")[0].strip()
                    if input_id.isdigit():
                        _run([binary, "move-sink-input", input_id, name])
        logger.info("Switched default sink to %s", name)
    elif tool == "wpctl" and sink_id:
        binary = _wpctl()
        if binary:
            _run([binary, "set-default", sink_id])
            logger.info("Switched default sink to %s", sink_id)
    _invalidate()


def handle_action(action: str, payload: dict, ctx: dict) -> bool:
    if action != "mute":
        return False
    tool = str(payload.get("tool", ""))
    if tool == "pactl":
        binary, target = _pactl(), str(payload.get("name", ""))
    else:
        binary, target = _wpctl(), str(payload.get("id", ""))
    if not binary or not target:
        return False
    _run([binary, "set-sink-mute" if tool == "pactl" else "set-mute", target, "toggle"])
    _invalidate()
    logger.info("Toggled mute on %s", target)
    return True


def clear_cache() -> int:
    _invalidate()
    return 0
