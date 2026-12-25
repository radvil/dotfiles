"""Theme/colorscheme switcher plugin for neoscope.

Trigger: ``/theme`` or ``theme`` (list colorschemes),
         ``/theme <name>`` / ``theme <name>`` (filter).

Enter applies the selected colorscheme (sets followSystem=false).
Also offers a "Follow system colors" option.

Themes come from the backend theme registry (backend.api): builtin
colorschemes (src/colorschemes/) plus any theme registered by plugins.
"""

import logging

from backend.api import PluginAPI

logger = logging.getLogger("neoscope.plugin.theme")

# Module-level handle populated by setup(); search() reads the registry.
_api: PluginAPI | None = None


def setup(api: PluginAPI) -> None:
    global _api
    _api = api


def _get_api() -> PluginAPI:
    # Fallback so the plugin still works even if setup() wasn't called.
    global _api
    if _api is None:
        _api = PluginAPI("theme", {"id": "theme"}, __file__)
    return _api


def _extract(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    if lowered in ("/theme", "theme", "/themes", "themes"):
        return ""
    for prefix in ("/theme ", "/themes ", "theme ", "themes ", "/theme:", "theme:"):
        if lowered.startswith(prefix):
            return q[len(prefix):].strip()
    return None


def search(query: str, ctx: dict) -> list[dict]:
    rest = _extract(query)
    if rest is None:
        return []
    api = _get_api()
    cfg = ctx.get("config") or {}
    # daemon config is not passed as "config of this plugin" in a special way;
    # read live config via backend for accurate active/follow state.
    from backend.config import load_config
    live = load_config()
    active = str(live.get("activeColorscheme", "tokyonight")).lower()
    follow = bool(live.get("followSystem", True))

    try:
        limit = max(1, int((ctx.get("options") or {}).get("limit", 12)))
    except (TypeError, ValueError):
        limit = 12

    terms = rest.lower().split()
    results = []

    label = "Follow system colors (kdeglobals)"
    if not terms or all(t in label.lower() for t in terms) or "system" in terms or "follow" in terms:
        subtitle = "Use KDE system colors"
        results.append({
            "title": label,
            "subtitle": subtitle,
            "icon": "preferences-desktop-color",
            "badge": "active" if follow else None,
            "payload": {"action": "follow-system"},
        })

    for entry in api.list_themes():
        name = str(entry.get("name", ""))
        hay = name.lower()
        if terms and not all(t in hay for t in terms):
            continue
        is_active = (hay == active and not follow)
        is_builtin = bool(entry.get("builtin"))
        name_l = name.lower()
        lovi_names = {
            "adelina","arlecchino","fuoco","laxasia","murphy","paracelsus",
            "patricia","romeo","simon","sophia","swampy","victor",
        }
        is_neovim = name_l in lovi_names or name_l.startswith("lovi-")
        if is_active:
            badge = "active"
        elif is_builtin:
            badge = "builtin"
        elif is_neovim:
            badge = "neovim"
        else:
            badge = None
        source = entry.get("source", "")
        subtitle = "Enter: apply colorscheme"
        if source and source.startswith("plugin:") and source != "plugin:theme":
            subtitle += f" · {source}"
        results.append({
            "title": name,
            "subtitle": subtitle,
            "icon": "preferences-desktop-color",
            "badge": badge,
            "payload": {"action": "set-colorscheme", "name": name},
        })
        if len(results) >= limit:
            break
    return results


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    api = _get_api()
    action = str(payload.get("action", ""))
    if action == "follow-system":
        api.apply_follow_system()
        logger.info("Theme: follow system enabled")
        return
    if action == "set-colorscheme":
        name = str(payload.get("name", "")).strip()
        if not name:
            return
        if api.apply_theme(name):
            logger.info("Theme: set colorscheme %s", name)
        else:
            logger.warning("Theme: unknown colorscheme %s", name)
