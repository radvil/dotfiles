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
from pathlib import Path

from . import themes

# QML slot names plugins may contribute to (ADR C1/C2). Unknown slots denied.
UI_SLOT_NAMES = {"detail", "searchbar", "row"}

logger = logging.getLogger("neoscope")


class PluginAPI:
    """API object passed to plugin.setup(api)."""

    def __init__(self, plugin_id: str, manifest: dict, plugin_dir, options: dict | None = None):
        self.plugin_id = plugin_id
        self.manifest = manifest
        self.plugin_dir = plugin_dir
        self.options = options if isinstance(options, dict) else {}
        self.logger = logging.getLogger(f"neoscope.plugin.{plugin_id}")
        # Contributions collected during setup().
        self.search_providers: list[dict] = []
        self.commands: list[dict] = []
        self.keybindings: list[dict] = []
        self.actions: list[dict] = []
        self.layout_hints: dict = {}
        self.ui_slots: list[dict] = []

    # ---- themes ----
    def register_theme(self, name: str, palette: dict, *, builtin: bool = False, on_activate=None) -> None:
        """Register a colorscheme. `palette` must include color keys (bg, fg, ...)."""
        themes.register_theme(
            name,
            palette,
            source=f"plugin:{self.plugin_id}",
            builtin=builtin,
            plugin=self.plugin_id,
            on_activate=on_activate,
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
        hook = themes.get_theme_activation(name)
        if callable(hook):
            try:
                hook(name)
            except Exception as exc:  # noqa: BLE001
                self.logger.warning("Theme on_activate failed for %s: %s", name, exc)
        return True

    def apply_follow_system(self) -> None:
        from .config import load_config, save_config
        from .ipc import send_ipc

        cfg = load_config()
        cfg["followSystem"] = True
        save_config(cfg)
        send_ipc({"cmd": "reload_config"})

    # ---- search providers ----
    def register_search_provider(self, provider) -> None:
        """Register a search provider contributed by this plugin.

        Provider may be a dict with keys:
          - search(query, ctx) -> list[dict]   (required)
          - activate(payload, ctx, secondary)  (required)
          - handle_action(action, payload, ctx) -> bool  (optional)
          - id / name (optional, defaults to plugin id)
          - showWhen ("always" | "no_results", defaults to manifest)

        Legacy plugins that only define module-level search/activate are
        auto-adapted by the loader; explicit registration is optional.
        """
        if provider is None:
            return
        # Allow passing a module/object with search/activate attributes.
        if not isinstance(provider, dict):
            provider = {
                "id": getattr(provider, "id", self.plugin_id),
                "search": getattr(provider, "search", None),
                "activate": getattr(provider, "activate", None),
                "handle_action": getattr(provider, "handle_action", None),
                "showWhen": getattr(provider, "showWhen", None),
            }
        entry = dict(provider)
        entry.setdefault("id", self.plugin_id)
        entry.setdefault("showWhen", self.manifest.get("showWhen", "always"))
        if not callable(entry.get("search")) or not callable(entry.get("activate")):
            self.logger.warning("register_search_provider: provider missing search/activate")
            return
        self.search_providers.append(entry)

    # ---- commands / keybindings / actions ----
    def register_command(self, name: str, handler, *, description: str = "", dangerous: bool = False) -> None:
        """Register a named command (callable via IPC/CLI and listed by /cmd).

        `dangerous=True` marks the command for two-step confirmation in the
        commandline plugin's UI before it runs.
        """
        if not isinstance(name, str) or not name.strip() or not callable(handler):
            self.logger.warning("register_command: invalid command")
            return
        self.commands.append({
            "id": name.strip(),
            "plugin": self.plugin_id,
            "handler": handler,
            "description": str(description or ""),
            "dangerous": bool(dangerous),
        })

    def register_keybinding(self, scope: str, combo: str, action: str) -> None:
        """Register a keybinding contribution (scope e.g. 'results')."""
        if not all(isinstance(v, str) and v.strip() for v in (scope, combo, action)):
            self.logger.warning("register_keybinding: invalid binding")
            return
        self.keybindings.append({
            "plugin": self.plugin_id,
            "scope": scope.strip(),
            "combo": combo.strip(),
            "action": action.strip(),
        })

    def register_action(self, action_id: str, handler, *, title: str = "", description: str = "") -> None:
        """Register an action handler (addressable by id)."""
        if not isinstance(action_id, str) or not action_id.strip() or not callable(handler):
            self.logger.warning("register_action: invalid action")
            return
        self.actions.append({
            "id": action_id.strip(),
            "plugin": self.plugin_id,
            "handler": handler,
            "title": str(title or action_id),
            "description": str(description or ""),
        })

    def register_ui_slot(self, slot: str, relative_path: str) -> None:
        """Register a plugin-supplied QML component for a UI slot (api >= 3).

        `slot` must be in UI_SLOT_NAMES; `relative_path` must resolve to a
        file inside this plugin's directory. Invalid registrations are
        dropped with a warning and never reach the UI.
        """
        if not isinstance(self.manifest.get("api", 1), int) or int(self.manifest.get("api", 1)) < 3:
            self.logger.warning("register_ui_slot requires api >= 3 (ignored)")
            return
        if slot not in UI_SLOT_NAMES:
            self.logger.warning("register_ui_slot: unknown slot %r (ignored)", slot)
            return
        if not isinstance(relative_path, str) or not relative_path or Path(relative_path).is_absolute():
            self.logger.warning("register_ui_slot: invalid path %r (ignored)", relative_path)
            return
        base = Path(self.plugin_dir).resolve()
        target = (base / relative_path).resolve()
        if not target.is_relative_to(base) or not target.is_file():
            self.logger.warning("register_ui_slot: %s not a file in plugin dir (ignored)", relative_path)
            return
        self.ui_slots.append({"slot": slot, "plugin": self.plugin_id, "path": str(target)})

    def register_layout_hints(self, hints: dict) -> None:
        """Register layout/UI hints (merged at resolve time; user config wins)."""
        if not isinstance(hints, dict):
            return
        for k, v in hints.items():
            if isinstance(k, str) and k:
                self.layout_hints[k] = v
