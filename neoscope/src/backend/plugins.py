"""Plugin discovery, validation and result normalisation.

See ``docs/plugin.md`` for the full contract.
"""

import importlib.util
import json
import logging
import os

from .paths import PLUGINS_DIR, USER_PLUGINS_DIR
from . import themes as _themes
from .api import PluginAPI

logger = logging.getLogger("neoscope")

# Supported manifest api versions. v1 = legacy search/activate plugins.
# v2 = adds setup(api), declarative THEMES, provider/command/action/keybinding
# contributions, preview/ui fields, and api.options. v1 remains fully supported.
SUPPORTED_PLUGIN_APIS = {1, 2}
PLUGIN_API = 2


def _plugin_config_section(cfg: dict, plugin_id: str) -> dict:
    plugins = cfg.get("plugins")
    if isinstance(plugins, dict):
        section = plugins.get(plugin_id)
        if isinstance(section, dict):
            return section
    return {}


def load_plugins(cfg: dict) -> dict[str, dict]:
    """Discover plugins/<id>/{plugin.json,plugin.py}.

    Loads bundled plugins (``BASE_DIR/plugins``) then user plugins
    (``~/.config/neoscope/plugins``). User plugins override bundled
    plugins with the same id.

    Broken, incompatible, or disabled plugins are skipped with a
    warning; a bad plugin must never take the daemon down.
    """
    _themes.load_builtin_themes()
    _themes.clear_plugin_themes()
    plugins: dict[str, dict] = {}

    plugin_dirs: list = []
    for base in (PLUGINS_DIR, USER_PLUGINS_DIR):
        if base.is_dir():
            plugin_dirs.append(base)

    seen_manifest_paths: set[str] = set()
    for base in plugin_dirs:
        for manifest_path in sorted(base.glob("*/plugin.json")):
            manifest_key = str(manifest_path.resolve())
            if manifest_key in seen_manifest_paths:
                continue
            seen_manifest_paths.add(manifest_key)
            plugin_dir = manifest_path.parent
            try:
                manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
                logger.warning("Skipping plugin %s: %s", manifest_path, exc)
                continue
            if not isinstance(manifest, dict):
                logger.warning("Skipping plugin %s: manifest is not a JSON object", manifest_path)
                continue
            plugin_id = manifest.get("id")
            if not isinstance(plugin_id, str) or plugin_id != plugin_dir.name:
                logger.warning(
                    "Skipping plugin %s: manifest id %r does not match directory name",
                    manifest_path,
                    plugin_id,
                )
                continue
            api_version = manifest.get("api", 1)
            if api_version not in SUPPORTED_PLUGIN_APIS:
                logger.warning(
                    "Skipping plugin %s: unsupported api %r (supported: %s)",
                    plugin_id,
                    api_version,
                    ", ".join(str(v) for v in sorted(SUPPORTED_PLUGIN_APIS)),
                )
                continue
            section = _plugin_config_section(cfg, plugin_id)
            if not bool(section.get("enabled", manifest.get("enabled", True))):
                continue
            entry = plugin_dir / "plugin.py"
            if not entry.is_file():
                logger.warning("Skipping plugin %s: missing plugin.py", plugin_id)
                continue
            try:
                spec = importlib.util.spec_from_file_location(
                    f"neoscope_plugin_{plugin_id}", entry
                )
                if spec is None or spec.loader is None:
                    logger.warning("Skipping plugin %s: cannot load %s", plugin_id, entry)
                    continue
                module = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(module)
            except Exception as exc:  # noqa: BLE001 - isolate broken plugins
                logger.warning("Skipping plugin %s: import failed: %s", plugin_id, exc)
                continue
            # Plugin setup hook (lazy.nvim-like): lets a plugin register themes/capabilities.
            api = PluginAPI(plugin_id, manifest, plugin_dir, options=section)
            setup = getattr(module, "setup", None)
            if callable(setup):
                try:
                    setup(api)
                except Exception as exc:  # noqa: BLE001 - isolate broken plugins
                    logger.warning("Plugin %s setup() failed: %s", plugin_id, exc)
            # Declarative themes: THEMES = {"name": {palette...}, ...}
            decl = getattr(module, "THEMES", None)
            if isinstance(decl, dict):
                for name, palette in decl.items():
                    if isinstance(name, str) and isinstance(palette, dict):
                        api.register_theme(name, palette)

            has_search = callable(getattr(module, "search", None))
            has_activate = callable(getattr(module, "activate", None))
            is_capability_only = False
            if not (has_search and has_activate):
                # Allow theme-only / capability-only plugins (no search UI).
                if setup is not None or isinstance(decl, dict):
                    is_capability_only = True
                    if not has_search:
                        module.search = lambda query, ctx: []  # type: ignore[attr-defined]
                    if not has_activate:
                        module.activate = lambda payload, ctx, secondary=False: None  # type: ignore[attr-defined]
                    has_search = has_activate = True
                else:
                    logger.warning(
                        "Skipping plugin %s: plugin.py must define search() and activate()",
                        plugin_id,
                    )
                    continue

            # Collect search providers: explicit (setup) or legacy auto-adapt.
            providers = list(api.search_providers)
            if not providers and not is_capability_only and has_search and has_activate:
                providers = [{
                    "id": plugin_id,
                    "search": module.search,
                    "activate": module.activate,
                    "handle_action": getattr(module, "handle_action", None),
                    "preview": getattr(module, "preview", None),
                    "showWhen": manifest.get("showWhen", "always"),
                }]

            if plugin_id in plugins:
                logger.info("Plugin %s overridden by %s", plugin_id, manifest_path)
            plugins[plugin_id] = {
                "manifest": manifest,
                "module": module,
                "dir": plugin_dir,
                "api": api,
                "search_providers": providers,
            }
    return plugins


def _resolve_plugin_asset(plugin: dict, value: object) -> str:
    """Theme name stays as-is; plugin-relative paths become absolute."""
    if not isinstance(value, str) or not value:
        return ""
    if not os.path.isabs(value):
        candidate = plugin["dir"] / value
        if candidate.exists():
            return str(candidate)
    return value


def _normalize_plugin_result(item: object, plugin: dict, provider_id: str = "") -> dict | None:
    if not isinstance(item, dict):
        return None
    title = item.get("title")
    if not isinstance(title, str) or not title.strip():
        return None
    manifest = plugin["manifest"]
    icon = _resolve_plugin_asset(
        plugin, item.get("icon") or manifest.get("icon", "")
    )
    # Search-bar icon: per-result override, else the plugin manifest's
    # declared searchBarIcon, else "" (default search glyph in QML).
    search_bar_icon = _resolve_plugin_asset(
        plugin, item.get("searchBarIcon") or manifest.get("searchBarIcon", "")
    )
    payload = item.get("payload")
    badge = item.get("badge")
    badges = item.get("badges")
    if not isinstance(badges, list):
        badges = [badge] if isinstance(badge, str) and badge else []
    else:
        badges = [str(b) for b in badges if str(b).strip()]
    result = {
        "kind": "plugin",
        "plugin": manifest["id"],
        "provider": provider_id or manifest["id"],
        "title": title,
        "subtitle": str(item.get("subtitle", "")),
        "icon": icon,
        "searchBarIcon": search_bar_icon,
        "payload": payload if isinstance(payload, dict) else {},
        "badges": badges,
    }
    if badges:
        result["badge"] = badges[0]
    # pass through declarative preview if present
    preview = item.get("preview")
    if isinstance(preview, dict):
        result["preview"] = preview
    # pass through declarative UI hints (style/decoration) if present
    ui = item.get("ui")
    if isinstance(ui, dict):
        result["ui"] = ui
    return result
