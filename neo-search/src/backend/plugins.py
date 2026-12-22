"""Plugin discovery, validation and result normalisation.

See ``docs/plugin.md`` for the full contract.
"""

import importlib.util
import json
import logging
import os

from .paths import PLUGINS_DIR

logger = logging.getLogger("neo-search")

PLUGIN_API = 1


def _plugin_config_section(cfg: dict, plugin_id: str) -> dict:
    plugins = cfg.get("plugins")
    if isinstance(plugins, dict):
        section = plugins.get(plugin_id)
        if isinstance(section, dict):
            return section
    return {}


def load_plugins(cfg: dict) -> dict[str, dict]:
    """Discover plugins/<id>/{plugin.json,plugin.py} under BASE_DIR.

    Broken, incompatible, or disabled plugins are skipped with a
    warning; a bad plugin must never take the daemon down.
    """
    plugins: dict[str, dict] = {}
    if not PLUGINS_DIR.is_dir():
        return plugins
    for manifest_path in sorted(PLUGINS_DIR.glob("*/plugin.json")):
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
        if manifest.get("api", PLUGIN_API) != PLUGIN_API:
            logger.warning(
                "Skipping plugin %s: unsupported api %r (expected %d)",
                plugin_id,
                manifest.get("api"),
                PLUGIN_API,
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
                f"neo_search_plugin_{plugin_id}", entry
            )
            if spec is None or spec.loader is None:
                logger.warning("Skipping plugin %s: cannot load %s", plugin_id, entry)
                continue
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
        except Exception as exc:  # noqa: BLE001 - isolate broken plugins
            logger.warning("Skipping plugin %s: import failed: %s", plugin_id, exc)
            continue
        if not callable(getattr(module, "search", None)) or not callable(
            getattr(module, "activate", None)
        ):
            logger.warning(
                "Skipping plugin %s: plugin.py must define search() and activate()",
                plugin_id,
            )
            continue
        plugins[plugin_id] = {"manifest": manifest, "module": module, "dir": plugin_dir}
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


def _normalize_plugin_result(item: object, plugin: dict) -> dict | None:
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
    return {
        "kind": "plugin",
        "plugin": manifest["id"],
        "title": title,
        "subtitle": str(item.get("subtitle", "")),
        "icon": icon,
        "searchBarIcon": search_bar_icon,
        "payload": payload if isinstance(payload, dict) else {},
    }
