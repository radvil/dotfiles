"""Runtime resolution (stage 1).

Resolves plugins + config + registries before the UI is started.
This is the single place that defines load/merge order.

Merge order (lowest -> highest precedence):
- core defaults (config.load_config)
- plugin manifest option defaults (plugins.<id>.*)
- user config.json (already loaded by load_config)
- runtime overrides (CLI/IPC) — applied later by handlers

Plugins are loaded (and may register themes via setup/THEMES) before
schemes are collected, so plugin-contributed themes are visible.
"""

from __future__ import annotations

import logging
from dataclasses import dataclass, field
from typing import Any

from .api import UI_SLOT_NAMES
from .apps import load_desktop_apps
from .config import load_colorschemes, load_config
from .plugins import load_plugins

logger = logging.getLogger("neoscope")


@dataclass
class ResolvedRuntime:
    config: dict[str, Any]
    plugins: dict[str, dict]
    schemes: dict[str, dict]
    apps: list[dict] = field(default_factory=list)
    search_providers: list[dict] = field(default_factory=list)
    commands: dict[str, dict] = field(default_factory=dict)
    keybindings: list[dict] = field(default_factory=list)
    actions: dict[str, dict] = field(default_factory=dict)
    layout_hints: dict[str, Any] = field(default_factory=dict)
    ui_slots: dict[str, dict] = field(default_factory=dict)


def _merge_plugin_defaults(cfg: dict, plugins: dict[str, dict]) -> None:
    """Fill missing plugins.<id> option keys from manifest defaults (user wins)."""
    plugins_cfg = cfg.setdefault("plugins", {})
    if not isinstance(plugins_cfg, dict):
        cfg["plugins"] = {}
        plugins_cfg = cfg["plugins"]
    for plugin_id, plugin in plugins.items():
        manifest = plugin.get("manifest") or {}
        defaults = manifest.get("options")
        if not isinstance(defaults, dict):
            continue
        section = plugins_cfg.setdefault(plugin_id, {})
        if not isinstance(section, dict):
            # user set a non-object; respect by leaving it alone
            continue
        for key, value in defaults.items():
            section.setdefault(key, value)


_LAYOUT_HINT_KEYS = ("searchPosition", "maxVisibleRows")


def _normalize_layout_hint(key: str, value: Any) -> Any:
    """Return validated hint value, or None if unsupported/invalid."""
    if key == "searchPosition":
        if isinstance(value, str) and value in ("top", "center", "bottom"):
            return value
        return None
    if key == "maxVisibleRows":
        if isinstance(value, bool) or not isinstance(value, int):
            return None
        if 1 <= value <= 20:
            return value
        return None
    return None


def _collect_contributions(plugins: dict[str, dict]) -> tuple[dict[str, dict], list[dict], dict[str, dict], dict[str, Any], dict[str, dict]]:
    """Collect command/action/keybinding/layout/UI-slot contributions from resolved plugins."""
    commands: dict[str, dict] = {}
    actions: dict[str, dict] = {}
    keybindings: list[dict] = []
    layout_hints: dict[str, Any] = {}
    ui_slots: dict[str, dict] = {}
    for plugin_id, plugin in plugins.items():
        api = plugin.get("api")
        manifest = plugin.get("manifest") or {}
        # Manifest-declared keybindings (compat) -> contributions.
        manifest_bindings = manifest.get("keybindings")
        if isinstance(manifest_bindings, dict):
            for action, combo in manifest_bindings.items():
                if isinstance(action, str) and isinstance(combo, str):
                    keybindings.append({
                        "plugin": plugin_id,
                        "scope": "results",
                        "combo": combo,
                        "action": action,
                    })
        if api is None:
            continue
        for cmd in getattr(api, "commands", []) or []:
            if isinstance(cmd, dict) and cmd.get("id"):
                commands[f"{plugin_id}:{cmd['id']}"] = cmd
                # also allow unqualified name if not taken
                commands.setdefault(cmd["id"], cmd)
        for action in getattr(api, "actions", []) or []:
            if isinstance(action, dict) and action.get("id"):
                actions[f"{plugin_id}:{action['id']}"] = action
                actions.setdefault(action["id"], action)
        for kb in getattr(api, "keybindings", []) or []:
            if isinstance(kb, dict):
                keybindings.append(kb)
        hints = getattr(api, "layout_hints", None)
        if isinstance(hints, dict):
            for k, v in hints.items():
                if not isinstance(k, str):
                    logger.warning("Plugin %s: invalid layout hint key %r (ignored)", plugin_id, k)
                    continue
                if k not in _LAYOUT_HINT_KEYS:
                    logger.warning("Plugin %s: unknown layout hint %r (ignored)", plugin_id, k)
                    continue
                normalized = _normalize_layout_hint(k, v)
                if normalized is None:
                    logger.warning("Plugin %s: invalid layout hint %s=%r (ignored)", plugin_id, k, v)
                    continue
                # first plugin wins for now (deterministic by load order)
                layout_hints.setdefault(k, normalized)
        for slot_entry in getattr(api, "ui_slots", []) or []:
            if isinstance(slot_entry, dict) and slot_entry.get("slot") in UI_SLOT_NAMES:
                slot_name = slot_entry["slot"]
                by_plugin = ui_slots.setdefault(slot_name, {})
                # first registration wins per (slot, plugin)
                if plugin_id not in by_plugin:
                    by_plugin[plugin_id] = {
                        "slot": slot_name,
                        "plugin": plugin_id,
                        "path": str(slot_entry.get("path", "")),
                    }
    return commands, keybindings, actions, layout_hints, ui_slots


def _build_search_providers(plugins: dict[str, dict]) -> list[dict]:
    """Adapt loaded plugins into ordered search providers.

    Order: "always"/default providers first, then "no_results" fallbacks.
    Uses explicit providers registered via api.register_search_provider();
    falls back to legacy module.search/activate auto-adaptation.
    """
    always = []
    no_results = []
    for plugin in plugins.values():
        manifest = plugin.get("manifest") or {}
        providers = plugin.get("search_providers")
        if providers is None:
            # Legacy fallback (should be rare; loader auto-adapts).
            providers = [{
                "id": manifest.get("id", ""),
                "search": getattr(plugin.get("module"), "search", None),
                "activate": getattr(plugin.get("module"), "activate", None),
                "handle_action": getattr(plugin.get("module"), "handle_action", None),
                "showWhen": manifest.get("showWhen", "always"),
            }]
        elif not isinstance(providers, list):
            providers = []
        for prov in providers:
            if not isinstance(prov, dict):
                continue
            entry = {
                "id": prov.get("id") or manifest.get("id", ""),
                "plugin": plugin,
                "manifest": manifest,
                "module": plugin.get("module"),
                "search": prov.get("search"),
                "activate": prov.get("activate"),
                "handle_action": prov.get("handle_action"),
                "showWhen": prov.get("showWhen", manifest.get("showWhen", "always")),
            }
            if not callable(entry["search"]) or not callable(entry["activate"]):
                continue
            if entry["showWhen"] == "no_results":
                no_results.append(entry)
            else:
                always.append(entry)
    return always + no_results


def resolve_runtime(*, load_apps: bool = True) -> ResolvedRuntime:
    cfg = load_config()
    # Load plugins first so plugin setup/THEMES can register themes/capabilities.
    plugins = load_plugins(cfg)
    _merge_plugin_defaults(cfg, plugins)
    # Collect schemes after plugin registration (builtins + plugin-registered).
    schemes = load_colorschemes()
    apps = load_desktop_apps() if load_apps else []
    search_providers = _build_search_providers(plugins)
    commands, keybindings, actions, layout_hints, ui_slots = _collect_contributions(plugins)
    return ResolvedRuntime(
        config=cfg,
        plugins=plugins,
        schemes=schemes,
        apps=apps,
        search_providers=search_providers,
        commands=commands,
        keybindings=keybindings,
        actions=actions,
        layout_hints=layout_hints,
        ui_slots=ui_slots,
    )
