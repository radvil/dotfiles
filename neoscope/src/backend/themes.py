"""Theme/colorscheme registry (public plugin API backend).

Themes are palettes (dicts with bg/fg/surface/muted/accent/border/...).
Sources:
- builtin: JSON files in src/colorschemes/ (shipped defaults)
- plugin: registered by plugins via setup(api) or a themes() hook

Plugins should use backend.api, not this module directly.
"""

import json
import logging
from pathlib import Path

from .paths import SCHEME_DIR

logger = logging.getLogger("neoscope")

# name -> {"palette": dict, "source": str, "builtin": bool, "plugin": str}
_REGISTRY: dict[str, dict] = {}


def _norm(name: str) -> str:
    return str(name).strip().lower()


def register_theme(name: str, palette: dict, *, source: str = "plugin", builtin: bool = False, plugin: str = "", on_activate=None) -> None:
    key = _norm(name)
    if not key or not isinstance(palette, dict):
        return
    data = dict(palette)
    data.setdefault("name", key)
    _REGISTRY[key] = {
        "palette": data,
        "source": source,
        "builtin": bool(builtin),
        "plugin": plugin,
        "on_activate": on_activate if callable(on_activate) else None,
    }


def unregister_plugin_themes(plugin_id: str) -> None:
    for key in [k for k, v in _REGISTRY.items() if v.get("plugin") == plugin_id]:
        del _REGISTRY[key]

def clear_plugin_themes() -> None:
    """Remove all non-builtin-dir themes (used before plugin reload)."""
    for key in [k for k, v in _REGISTRY.items() if v.get("source") != "builtin-dir"]:
        del _REGISTRY[key]


def load_builtin_themes() -> None:
    """Load bundled themes from SCHEME_DIR (idempotent refresh)."""
    # remove previous builtin dir entries
    for key in [k for k, v in _REGISTRY.items() if v.get("source") == "builtin-dir"]:
        del _REGISTRY[key]
    if not SCHEME_DIR.exists():
        return
    for p in sorted(SCHEME_DIR.glob("*.json")):
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                logger.warning("Skipping colorscheme %s: expected JSON object", p)
                continue
            key = p.stem.lower()
            data.setdefault("name", key)
            register_theme(key, data, source="builtin-dir", builtin=True)
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            logger.warning("Skipping colorscheme %s: %s", p, exc)


def list_themes() -> list[dict]:
    """Return theme entries sorted (builtins first, then name)."""
    items = list(_REGISTRY.values())
    items.sort(key=lambda e: (0 if e.get("builtin") else 1, str(e["palette"].get("name", "")).lower()))
    return [
        {
            "name": e["palette"].get("name", ""),
            "palette": dict(e["palette"]),
            "source": e.get("source", ""),
            "builtin": bool(e.get("builtin")),
            "plugin": e.get("plugin", ""),
        }
        for e in items
    ]


def get_theme(name: str):
    entry = _REGISTRY.get(_norm(name))
    return dict(entry["palette"]) if entry else None


def get_theme_entry(name: str):
    entry = _REGISTRY.get(_norm(name))
    if not entry:
        return None
    return {
        "name": entry["palette"].get("name", _norm(name)),
        "palette": dict(entry["palette"]),
        "source": entry.get("source", ""),
        "builtin": bool(entry.get("builtin")),
        "plugin": entry.get("plugin", ""),
    }


def get_theme_activation(name: str):
    entry = _REGISTRY.get(_norm(name))
    if not entry:
        return None
    hook = entry.get("on_activate")
    return hook if callable(hook) else None


def all_palettes() -> dict[str, dict]:
    """Compat: name -> palette dict (what daemon/UI expects)."""
    return {name: dict(entry["palette"]) for name, entry in _REGISTRY.items()}
