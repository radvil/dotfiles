"""Public API for neoscope plugins.

This is the stable surface plugins may use. It keeps plugins decoupled
from daemon internals.

Usage from a plugin:

    def setup(api):
        api.register_theme("mytheme", {"bg": "#111", "fg": "#eee", ...})

or declaratively:

    THEMES = {
        "mytheme": {"bg": "#111", "fg": "#eee", ...}
    }

Themes registered here are available to the /theme switcher and to the
daemon (cycle/set-colorscheme).
"""

import logging

from . import themes

logger = logging.getLogger("neoscope")


class PluginAPI:
    """API object passed to plugin.setup(api)."""

    def __init__(self, plugin_id: str, manifest: dict, plugin_dir):
        self.plugin_id = plugin_id
        self.manifest = manifest
        self.plugin_dir = plugin_dir
        self.logger = logging.getLogger(f"neoscope.plugin.{plugin_id}")

    # ---- themes ----
    def register_theme(self, name: str, palette: dict, *, builtin: bool = False) -> None:
        """Register a colorscheme. `palette` must include color keys (bg, fg, ...)."""
        themes.register_theme(
            name,
            palette,
            source=f"plugin:{self.plugin_id}",
            builtin=builtin,
            plugin=self.plugin_id,
        )

    def unregister_themes(self) -> None:
        themes.unregister_plugin_themes(self.plugin_id)

    def list_themes(self) -> list[dict]:
        """List registered themes (each: name, palette, source, builtin, plugin)."""
        return themes.list_themes()

    def get_theme(self, name: str):
        return themes.get_theme(name)

    def apply_theme(self, name: str) -> bool:
        """Apply a theme by name (writes config + reloads daemon). Returns True on success."""
        from .config import load_config, save_config
        from .ipc import send_ipc

        name = str(name).strip().lower()
        if not name or themes.get_theme(name) is None:
            return False
        cfg = load_config()
        cfg["followSystem"] = False
        cfg["activeColorscheme"] = name
        save_config(cfg)
        send_ipc({"cmd": "reload_config"})
        return True

    def apply_follow_system(self) -> None:
        from .config import load_config, save_config
        from .ipc import send_ipc

        cfg = load_config()
        cfg["followSystem"] = True
        save_config(cfg)
        send_ipc({"cmd": "reload_config"})
