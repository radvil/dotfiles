"""Commandline plugin: run SPECIFIC REGISTERED commands only.

Trigger: ``/cmd`` (list registered commands) or ``/cmd <words>``
(filter). There is no arbitrary shell: the query only *filters* the
registered-command list; activation runs either this plugin's own
allowlisted argv or dispatches another plugin's registered command
through the daemon IPC ``command`` handler.

Defaults (registered in ``setup``):
  - Reboot / Power Off  (dangerous: two-step Enter confirmation)
  - Lock Screen         (dangerous: two-step Enter confirmation)
  - Clear Cache         (direct: all plugin caches via daemon IPC,
                         which also rebuilds the app index)
  - Switch to Dark/Light Mode (applies kapture preset, skips wallpaper/panel-layout; also sets neoscope theme)

Two-step confirmation: this plugin binds ``Return`` (manifest
``keybindings.confirm`` -> ``handle_action``), so pressing Enter on a
dangerous command only *arms* it and the overlay stays open, swapping
the list to a single confirm row carrying a one-time nonce; pressing
Enter again executes and hides the overlay. While armed, ``/cmd`` shows
only that confirm row; the arm (10s) survives the overlay being
hidden/reopened (blur or toggle) within the window. Non-dangerous
commands (e.g. Clear Cache) execute immediately and hide the overlay.
(Mouse-click activation still goes through ``activate()`` and closes
the overlay; reopening ``/cmd`` within the window shows the same
confirm row for an armed dangerous command.) For commands owned by
other plugins the arm also registers a daemon-side token (``arm_command``
IPC) and the daemon's ``command`` handler refuses dangerous execution
without it, so direct IPC/CLI invocation cannot bypass confirmation.

See docs/plugin.md §9k.
"""

import logging
import secrets
import shutil
import subprocess
import time

logger = logging.getLogger("neoscope.plugin.commandline")

_api = None
_CONFIRM_TTL_SECONDS = 10.0
# Armed (awaiting confirmation) qualified ids -> (monotonic expiry,
# one-time nonce, daemon arm token for foreign commands or "").
_pending: dict[str, tuple[float, str, str]] = {}

# Own allowlisted defaults. `argv: None` marks the special Clear Cache action.
_DEFAULT_COMMANDS = [
    {"id": "reboot", "title": "Reboot", "description": "Restart the system",
     "dangerous": True, "argv": ["systemctl", "reboot"], "icon": "system-reboot"},
    {"id": "poweroff", "title": "Power Off", "description": "Shut down the system",
     "dangerous": True, "argv": ["systemctl", "poweroff"], "icon": "system-shutdown"},
    {"id": "lockscreen", "title": "Lock Screen", "description": "Lock the current session",
     "dangerous": True, "argv": ["loginctl", "lock-session"], "icon": "system-lock-screen"},
    {"id": "clear-cache", "title": "Clear Cache",
     "description": "Clear plugin caches and rebuild app index",
     "dangerous": False, "argv": None, "icon": "edit-clear-history"},
    {"id": "switch-dark-mode", "title": "Switch to Dark Mode",
     "description": "Apply kapture default-dark preset + lovi-sophia theme",
     "dangerous": False,
     "argv": ["kapture", "apply", "default-dark", "--theme=light", "--no-overlay",
              "--skip=wallpaper,window-rules,panel-layout", "--yes"],
     "icon": "weather-clear-night"},
    {"id": "switch-light-mode", "title": "Switch to Light Mode",
     "description": "Apply kapture default-light preset + lovi-patricia theme",
     "dangerous": False,
     "argv": ["kapture", "apply", "default-light", "--theme=dark", "--no-overlay",
              "--skip=wallpaper,window-rules,panel-layout", "--yes"],
     "icon": "weather-clear"},
]
_BY_ID = {cmd["id"]: cmd for cmd in _DEFAULT_COMMANDS}
_DANGEROUS_IDS = {cmd["id"] for cmd in _DEFAULT_COMMANDS if cmd.get("dangerous")}


def _qualified(command_id: str, plugin_id: str) -> str:
    return f"{plugin_id}:{command_id}" if plugin_id else command_id


def _is_dangerous(payload: dict, command_id: str, plugin_id: str) -> bool:
    if bool(payload.get("dangerous")):
        return True
    # Registry fallback: treat known built-in dangerous commands as dangerous
    # even if the payload flag is missing/stale.
    return plugin_id in ("", "commandline") and command_id in _DANGEROUS_IDS


def _run(argv: list[str]) -> dict:
    binary = shutil.which(argv[0])
    if not binary:
        logger.warning("%s not found; command unavailable", argv[0])
        return {"ok": False, "error": f"{argv[0]} not found"}
    try:
        completed = subprocess.run(
            [binary, *argv[1:]], capture_output=True, text=True, timeout=10, check=False
        )
    except OSError as exc:
        logger.warning("Command %s failed: %s", argv[0], exc)
        return {"ok": False, "error": str(exc)}
    if completed.returncode != 0:
        detail = (completed.stderr or completed.stdout or "").strip()[:200]
        logger.warning("Command %s exited %s: %s", argv[0], completed.returncode, detail)
    return {"ok": completed.returncode == 0, "returncode": completed.returncode}


def _send_ipc(payload: dict) -> dict:
    try:
        from backend.ipc import send_ipc

        return send_ipc(payload) or {}
    except Exception as exc:  # noqa: BLE001 - plugin must stay crash-isolated
        logger.warning("commandline IPC dispatch failed: %s", exc)
        return {"ok": False, "error": str(exc)}


def _notify(title: str, body: str = "") -> None:
    binary = shutil.which("notify-send")
    if not binary:
        return
    try:
        subprocess.Popen(
            [binary, title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError as exc:
        logger.warning("notify-send failed: %s", exc)


def _execute_default(command_id: str) -> dict:
    meta = _BY_ID.get(command_id)
    if meta is None:
        return {"ok": False, "error": f"unknown command: {command_id}"}
    if meta["argv"] is None:  # Clear Cache: daemon clears all caches + rebuilds apps.
        return _send_ipc({"cmd": "clear_cache"})
    return _run(meta["argv"])


def _make_handler(command_id: str):
    def handler(args, ctx):  # IPC/CLI registered-command handler signature
        return _execute_default(command_id)

    return handler


# Neoscope colorscheme to apply alongside dark/light mode commands.
_MODE_THEME = {
    "switch-dark-mode": "lovi-sophia",
    "switch-light-mode": "lovi-patricia",
}


def setup(api):
    """Register the default commands so /cmd and IPC share one registry."""
    global _api
    _api = api
    for meta in _DEFAULT_COMMANDS:
        api.register_command(
            meta["id"],
            _make_handler(meta["id"]),
            description=meta["description"],
            dangerous=meta["dangerous"],
        )


def _trigger_filter(query: str) -> str | None:
    """Return the /cmd filter text, or None when this is not a /cmd query."""
    parts = query.strip().split(None, 1)
    if not parts or parts[0].lower() != "/cmd":
        return None
    return parts[1].lower() if len(parts) > 1 else ""


def _commands(ctx: dict) -> list[dict]:
    """Registered commands from ctx (daemon), with own defaults as fallback."""
    found: dict[str, dict] = {}
    raw = ctx.get("commands") if isinstance(ctx, dict) else None
    if isinstance(raw, list):
        for item in raw:
            if not isinstance(item, dict):
                continue
            cid = str(item.get("id") or "").strip()
            if not cid:
                continue
            plugin_id = str(item.get("plugin") or "").strip()
            qid = _qualified(cid, plugin_id)
            if qid in found:
                continue
            meta = _BY_ID.get(cid) if plugin_id in ("", "commandline") else None
            found[qid] = {
                "id": cid,
                "plugin": plugin_id,
                "qualified": qid,
                "title": meta["title"] if meta else cid.replace("-", " ").replace("_", " ").title(),
                "description": str(item.get("description") or (meta["description"] if meta else "")),
                "dangerous": bool(item.get("dangerous")),
            }
            icon = item.get("icon") or (meta.get("icon") if meta else None)
            if icon:
                found[qid]["icon"] = str(icon)
    order = []
    for meta in _DEFAULT_COMMANDS:  # own defaults first, in declared order
        qid = _qualified(meta["id"], "commandline")
        entry = found.pop(qid, None) or found.pop(meta["id"], None)
        if entry is None:
            entry = {
                "id": meta["id"], "plugin": "commandline", "qualified": qid,
                "title": meta["title"], "description": meta["description"],
                "dangerous": meta["dangerous"],
            }
        if meta.get("icon") and not entry.get("icon"):
            entry["icon"] = meta["icon"]
        entry["qualified"] = qid
        entry["plugin"] = "commandline"
        order.append(entry)
    order.extend(sorted(found.values(), key=lambda c: (c["plugin"], c["id"])))
    return order


def _prune_pending() -> None:
    now = time.monotonic()
    for qid in [q for q, entry in _pending.items() if entry[0] <= now]:
        del _pending[qid]


def _matches(cmd: dict, needle: str) -> bool:
    if not needle:
        return True
    haystack = f"{cmd['id']} {cmd['title']} {cmd['description']} {cmd['plugin']}".lower()
    return all(word in haystack for word in needle.split())


def search(query: str, ctx: dict) -> list[dict]:
    needle = _trigger_filter(query)
    if needle is None:
        return []
    _prune_pending()
    commands = _commands(ctx if isinstance(ctx, dict) else {})

    # While armed, /cmd is confirm-only (regardless of filter text).
    for cmd in commands:
        armed = _pending.get(cmd["qualified"])
        if armed is not None:
            result = {
                "title": f"Confirm: {cmd['title']}?",
                "subtitle": f"Press Enter again to execute · {cmd['description']}",
                "badges": ["⚠ Danger"],
                "ui": {"row": {"badgeTone": "warning"}},
                "payload": {
                    "command_id": cmd["qualified"],
                    "id": cmd["id"],
                    "plugin": cmd["plugin"],
                    "dangerous": True,
                    "confirm": True,
                    "nonce": armed[1],
                },
            }
            if cmd.get("icon"):
                result["icon"] = cmd["icon"]
            return [result]

    results = []
    for cmd in commands:
        if not _matches(cmd, needle):
            continue
        hint = "Enter: confirm needed" if cmd["dangerous"] else "Enter: run"
        owner = f" · {cmd['plugin']}" if cmd["plugin"] and cmd["plugin"] != "commandline" else ""
        result = {
            "title": cmd["title"],
            "subtitle": f"Command · {hint}{owner}",
            "payload": {
                "command_id": cmd["qualified"],
                "id": cmd["id"],
                "plugin": cmd["plugin"],
                "dangerous": cmd["dangerous"],
                "confirm": False,
            },
        }
        if cmd.get("icon"):
            result["icon"] = cmd["icon"]
        if cmd["dangerous"]:
            result["badges"] = ["⚠ Danger"]
            result["ui"] = {"row": {"badgeTone": "warning"}}
        results.append(result)
    return results


def _run_payload(payload: dict) -> str:
    """Arm or execute the command in `payload`.

    Returns: "armed" (kept open for confirm), "executed", or "refused".
    """
    if not isinstance(payload, dict):
        return "refused"
    command_id = str(payload.get("id") or "")
    plugin_id = str(payload.get("plugin") or "")
    qualified = str(payload.get("command_id") or _qualified(command_id, plugin_id))
    if not command_id:
        return "refused"

    own_default = plugin_id == "commandline" and command_id in _BY_ID
    dangerous = _is_dangerous(payload, command_id, plugin_id)
    arm_token = ""
    if dangerous:
        _prune_pending()
        if not payload.get("confirm"):
            nonce = secrets.token_hex(8)
            if not own_default:
                resp = _send_ipc({"cmd": "arm_command", "name": qualified})
                if not resp.get("ok"):
                    logger.warning("commandline: %s arm refused: %s", qualified, resp.get("error", "unknown error"))
                    return "refused"
                arm_token = str(resp.get("token") or "")
            _pending[qualified] = (
                time.monotonic() + _CONFIRM_TTL_SECONDS,
                nonce,
                arm_token,
            )
            logger.warning("commandline: %s armed; press Enter again to confirm", qualified)
            return "armed"
        armed = _pending.get(qualified)
        if armed is None or str(payload.get("nonce") or "") != armed[1]:
            logger.warning("commandline: %s confirm refused (no live arm/nonce match)", qualified)
            return "refused"
        _pending.pop(qualified, None)
        arm_token = armed[2]

    if own_default:
        result = _execute_default(command_id)
    else:
        result = _send_ipc({"cmd": "command", "name": qualified, "args": {"confirm_token": arm_token}})
    ok = not (isinstance(result, dict) and result.get("ok") is False)
    if not ok:
        logger.warning("commandline: %s failed: %s", qualified, (result or {}).get("error", "unknown error"))
    # Clear Cache: notify the user (KDE/notify-send) with outcome.
    if own_default and command_id == "clear-cache":
        if ok:
            apps = result.get("apps") if isinstance(result, dict) else None
            body = f"Plugin caches cleared, app index rebuilt ({apps} apps)." if apps is not None else "Plugin caches cleared and app index rebuilt."
            _notify("Neoscope: cache cleared", body)
        else:
            _notify("Neoscope: clear cache failed", str((result or {}).get("error", "unknown error")))
    # Dark/Light mode: also switch neoscope colorscheme.
    if own_default and ok and command_id in _MODE_THEME and _api is not None:
        theme_name = _MODE_THEME[command_id]
        if _api.apply_theme(theme_name):
            logger.info("commandline: applied neoscope theme %s", theme_name)
        else:
            logger.warning("commandline: failed to apply neoscope theme %s", theme_name)
    return "executed"


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    _run_payload(payload)


def handle_action(action: str, payload: dict, ctx: dict) -> bool:
    """Enter (manifest keybinding ``confirm``).

    Dangerous commands: first press arms (overlay stays open, confirm
    row shown), second press executes then hides. Non-dangerous commands
    execute immediately and hide. Returning True marks the action handled.
    """
    if action != "confirm":
        return False
    status = _run_payload(payload)
    if status == "executed":
        # Hide after execution so non-dangerous commands (e.g. Clear Cache)
        # don't leave the overlay open; dangerous confirmed actions also close.
        _send_ipc({"cmd": "hide"})
    # "armed" keeps overlay open to show confirm row; "refused" keeps it open.
    return status in ("armed", "executed", "refused")


def clear_cache() -> int:
    # Own cache is empty; Clear Cache execution clears every plugin via the
    # daemon clear_cache IPC (which also rebuilds the app index).
    return 0
