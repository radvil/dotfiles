"""config.json + colorschemes loading/saving (no Qt dependency)."""

import json
import logging
import os
import tempfile

from .paths import BASE_DIR, CONFIG_PATH
from . import themes

logger = logging.getLogger("neoscope")


def load_colorschemes() -> dict[str, dict]:
    """Load builtin themes into the registry and return all registered palettes.

    Plugin-registered themes are included if plugins have been loaded.
    """
    themes.load_builtin_themes()
    return themes.all_palettes()


def load_config() -> dict:
    cfg = {
        "followSystem": True,
        "activeColorscheme": "tokyonight",
        "bufferTimeoutMs": 2000,
        "maxResults": 12,
        "searchPosition": "center",
        "plugins": {},
    }
    if CONFIG_PATH.exists():
        try:
            loaded = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                cfg.update(loaded)
            else:
                logger.warning("Ignoring %s: expected JSON object", CONFIG_PATH)
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            logger.warning("Failed to load config %s: %s", CONFIG_PATH, exc)
    # Coerce/validate so a bad hand-edited config can't crash the daemon.
    cfg["followSystem"] = bool(cfg.get("followSystem", True))
    for key, minimum in (("bufferTimeoutMs", 0), ("maxResults", 1)):
        try:
            cfg[key] = max(minimum, int(cfg[key]))
        except (TypeError, ValueError):
            cfg[key] = {"bufferTimeoutMs": 2000, "maxResults": 12}[key]
            logger.warning("Invalid %s in config, using default %s", key, cfg[key])
    if not isinstance(cfg.get("activeColorscheme"), str) or not cfg["activeColorscheme"]:
        cfg["activeColorscheme"] = "tokyonight"
    if not isinstance(cfg.get("plugins"), dict):
        cfg["plugins"] = {}
    if cfg.get("searchPosition") not in ("top", "center", "bottom"):
        cfg["searchPosition"] = "center"
    if "maxVisibleRows" in cfg:
        try:
            cfg["maxVisibleRows"] = max(1, min(20, int(cfg["maxVisibleRows"])))
        except (TypeError, ValueError):
            logger.warning("Invalid maxVisibleRows in config, ignoring")
            cfg.pop("maxVisibleRows", None)
    return cfg


def save_config(cfg: dict) -> None:
    BASE_DIR.mkdir(parents=True, exist_ok=True)
    # Atomic write: a crash mid-write must not corrupt config.json.
    fd, tmp = tempfile.mkstemp(dir=BASE_DIR, prefix=".config-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(json.dumps(cfg, indent=2) + "\n")
        os.replace(tmp, CONFIG_PATH)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
