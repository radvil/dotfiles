"""KDE ``kdeglobals`` -> overlay palette mapping."""

import configparser
import logging

from .paths import DEFAULT_PALETTE, KDEGLOBALS_PATH

logger = logging.getLogger("neoscope")


def _read_kde_scheme_name(cp: configparser.ConfigParser) -> str:
    # KDE Plasma stores active scheme name in kdeglobals.
    for section, key in (("General", "ColorScheme"), ("KDE", "ColorScheme")):
        name = cp.get(section, key, fallback="").strip()
        if name:
            return name
    return "system"


def read_kde_palette() -> dict:
    pal = dict(DEFAULT_PALETTE)
    if not KDEGLOBALS_PATH.exists():
        return pal
    cp = configparser.ConfigParser(interpolation=None)
    try:
        cp.read(KDEGLOBALS_PATH, encoding="utf-8")
    except (configparser.Error, OSError, UnicodeDecodeError) as exc:
        logger.warning(
            "Failed to read %s, using default palette: %s", KDEGLOBALS_PATH, exc
        )
        return pal

    def rgb_to_hex(val: str, fallback: str) -> str:
        if not isinstance(val, str):
            return fallback
        parts = [p.strip() for p in val.split(",")[:3]]
        if len(parts) < 3:
            return fallback
        try:
            r, g, b = (int(p) for p in parts)
            return f"#{r:02x}{g:02x}{b:02x}"
        except ValueError:
            return fallback

    win_bg = cp.get("Colors:Window", "BackgroundNormal", fallback="")
    win_fg = cp.get("Colors:Window", "ForegroundNormal", fallback="")
    view_bg = cp.get("Colors:View", "BackgroundNormal", fallback=win_bg)
    sel_bg = cp.get("Colors:Selection", "BackgroundNormal", fallback="")
    inactive = cp.get("Colors:Window", "ForegroundInactive", fallback=win_fg)

    pal.update(
        {
            "name": _read_kde_scheme_name(cp),
            "bg": rgb_to_hex(win_bg, pal["bg"]),
            "surface": rgb_to_hex(view_bg, pal["surface"]),
            "fg": rgb_to_hex(win_fg, pal["fg"]),
            "muted": rgb_to_hex(inactive, pal["muted"]),
            "accent": rgb_to_hex(sel_bg, pal["accent"]),
            "border": rgb_to_hex(sel_bg, pal["border"]),
        }
    )
    return pal
