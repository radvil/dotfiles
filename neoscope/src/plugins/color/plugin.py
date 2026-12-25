"""Color converter plugin for neoscope.

Parses a color in any common notation and offers one result per
target format (HEX, RGB, HSL, HSV), with alpha/opacity throughout:

  - hex:   ``#rgb``, ``#rgba``, ``#rrggbb``, ``#rrggbbaa``
  - func:  ``rgb(r,g,b)``, ``rgba(r,g,b,a)`` (0-255 or % channels,
           alpha as 0-1 float or %), ``hsl(h,s%,l%)`` / ``hsla(...)``,
           ``hsv(h,s%,v%)`` / ``hsb(...)``
  - names: ``red``, ``transparent``, … (small built-in table)

Enter copies the selected format; Alt+Enter copies all formats
(one per line). The result/search-bar icon is a live swatch of the
color itself (checkerboard under transparency), cached per exact
RGBA value under $XDG_RUNTIME_DIR. See docs/plugin.md §9e.
"""

import colorsys
import logging
import os
import re
import shutil
import subprocess
from pathlib import Path

logger = logging.getLogger("neoscope.plugin.color")


def setup(api):
    """Register QML slots (tasks C2/C3 demos; see docs/qml-slot-adr.md)."""
    api.register_ui_slot("detail", "detail.qml")
    api.register_ui_slot("searchbar", "searchbar.qml")

_NAMED = {
    "black": (0, 0, 0, 1.0), "white": (255, 255, 255, 1.0),
    "red": (255, 0, 0, 1.0), "green": (0, 128, 0, 1.0),
    "lime": (0, 255, 0, 1.0), "blue": (0, 0, 255, 1.0),
    "yellow": (255, 255, 0, 1.0), "cyan": (0, 255, 255, 1.0),
    "aqua": (0, 255, 255, 1.0), "magenta": (255, 0, 255, 1.0),
    "fuchsia": (255, 0, 255, 1.0), "orange": (255, 165, 0, 1.0),
    "purple": (128, 0, 128, 1.0), "pink": (255, 192, 203, 1.0),
    "brown": (165, 42, 42, 1.0), "gray": (128, 128, 128, 1.0),
    "grey": (128, 128, 128, 1.0), "silver": (192, 192, 192, 1.0),
    "gold": (255, 215, 0, 1.0), "navy": (0, 0, 128, 1.0),
    "teal": (0, 128, 128, 1.0), "maroon": (128, 0, 0, 1.0),
    "olive": (128, 128, 0, 1.0), "transparent": (0, 0, 0, 0.0),
}

_HEX_RE = re.compile(r"^#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$")
_RGB_RE = re.compile(
    r"^rgba?\(\s*([^,]+?)\s*,\s*([^,]+?)\s*,\s*([^,]+?)"
    r"(?:\s*,\s*([^()]+?))?\s*\)$"
)
_HSL_RE = re.compile(
    r"^(hsl|hsla|hsv|hsb)\(\s*(\d+(?:\.\d+)?)(?:deg)?\s*,\s*"
    r"(\d+(?:\.\d+)?)%\s*,\s*(\d+(?:\.\d+)?)%"
    r"(?:\s*,\s*([^()]+?))?\s*\)$"
)


def _clamp8(value: float) -> int:
    return max(0, min(255, round(value)))


def _channel(token: str) -> int | None:
    token = token.strip()
    try:
        if token.endswith("%"):
            return _clamp8(float(token[:-1]) * 255 / 100)
        return _clamp8(float(token))
    except ValueError:
        return None


def _alpha(token: str | None) -> float | None:
    if token is None:
        return 1.0
    token = token.strip()
    try:
        if token.endswith("%"):
            return max(0.0, min(1.0, float(token[:-1]) / 100))
        return max(0.0, min(1.0, float(token)))
    except ValueError:
        return None


def _parse(query: str) -> tuple[int, int, int, float] | None:
    q = query.strip().lower()
    if q in _NAMED:
        return _NAMED[q]
    m = _HEX_RE.match(q)
    if m:
        h = m.group(1)
        if len(h) in (3, 4):
            values = [int(ch * 2, 16) for ch in h]
        else:
            values = [int(h[i:i + 2], 16) for i in range(0, len(h), 2)]
        alpha = values[3] / 255 if len(values) == 4 else 1.0
        return values[0], values[1], values[2], alpha
    m = _RGB_RE.match(q)
    if m:
        r_ch = _channel(m.group(1))
        g_ch = _channel(m.group(2))
        b_ch = _channel(m.group(3))
        alpha = _alpha(m.group(4))
        if r_ch is None or g_ch is None or b_ch is None or alpha is None:
            return None
        return r_ch, g_ch, b_ch, alpha
    m = _HSL_RE.match(q)
    if m:
        func, hue = m.group(1), float(m.group(2)) % 360
        second = min(100.0, float(m.group(3))) / 100
        third = min(100.0, float(m.group(4))) / 100
        alpha = _alpha(m.group(5))
        if alpha is None:
            return None
        if func in ("hsl", "hsla"):
            r, g, b = colorsys.hls_to_rgb(hue / 360, third, second)
        else:
            r, g, b = colorsys.hsv_to_rgb(hue / 360, second, third)
        return _clamp8(r * 255), _clamp8(g * 255), _clamp8(b * 255), alpha
    return None


def _fmt_alpha(alpha: float) -> str:
    return f"{round(alpha, 3):g}"


def _formats(r: int, g: int, b: int, a: float) -> list[tuple[str, str]]:
    alpha_byte = _clamp8(a * 255)
    hex_str = f"#{r:02X}{g:02X}{b:02X}" + (f"{alpha_byte:02X}" if a < 1 else "")
    if a < 1:
        rgb_str = f"rgba({r}, {g}, {b}, {_fmt_alpha(a)})"
    else:
        rgb_str = f"rgb({r}, {g}, {b})"
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    hue = round(h * 360) % 360
    if a < 1:
        hsl_str = f"hsla({hue}, {round(s * 100)}%, {round(l * 100)}%, {_fmt_alpha(a)})"
    else:
        hsl_str = f"hsl({hue}, {round(s * 100)}%, {round(l * 100)}%)"
    hv, sv, vv = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    hsv_str = f"hsv({round(hv * 360) % 360}, {round(sv * 100)}%, {round(vv * 100)}%"
    if a < 1:
        hsv_str += f", {_fmt_alpha(a)})"
    else:
        hsv_str += ")"
    return [("HEX", hex_str), ("RGB", rgb_str), ("HSL", hsl_str), ("HSV", hsv_str)]


def _cache_dir() -> Path:
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    return runtime / "neoscope-color-swatches"


def clear_cache() -> int:
    """Remove all cached swatch SVGs; return bytes freed."""
    cache = _cache_dir()
    size = 0
    if cache.exists():
        for path in cache.rglob("*"):
            try:
                if path.is_file():
                    size += path.stat().st_size
            except OSError:
                continue
    shutil.rmtree(cache, ignore_errors=True)
    return size


def _swatch_path(r: int, g: int, b: int, a: float) -> str | None:
    alpha_byte = _clamp8(a * 255)
    cache = _cache_dir()
    path = cache / f"{r:02x}{g:02x}{b:02x}{alpha_byte:02x}.svg"
    if path.exists():
        return str(path)
    opacity = f' fill-opacity="{_fmt_alpha(a)}"' if a < 1 else ""
    squares = []
    for row in range(4):
        for col in range(4):
            if (row + col) % 2 == 0:
                squares.append(
                    f'<rect x="{col * 12}" y="{row * 12}" width="12" height="12"/>'
                )
    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
        f'<g fill="#cccccc">{"".join(squares)}</g>'
        f'<rect width="48" height="48" fill="#{r:02X}{g:02X}{b:02X}"{opacity}/>'
        "</svg>"
    )
    try:
        cache.mkdir(parents=True, exist_ok=True)
        path.write_text(svg, encoding="utf-8")
    except OSError as exc:
        logger.warning("Could not write color swatch: %s", exc)
        return None
    return str(path)


def search(query: str, ctx: dict) -> list[dict]:
    parsed = _parse(query)
    if parsed is None:
        return []
    r, g, b, a = parsed
    formats = _formats(r, g, b, a)
    full = "\n".join(value for _label, value in formats)
    swatch = _swatch_path(r, g, b, a)
    results = []
    for label, value in formats:
        results.append(
            {
                "title": value,
                "subtitle": f"{label} · Enter: copy · Alt+Enter: copy all formats",
                "icon": swatch or "palette.svg",
                "searchBarIcon": swatch or "palette.svg",
                "payload": {"value": value, "full": full},
            }
        )
    return results


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    value = str(payload.get("value", "")).strip()
    if not value:
        return
    _copy(str(payload.get("full", value)) if secondary else value)


def _copy(text: str) -> None:
    tools: list[list[str]] = []
    if os.environ.get("WAYLAND_DISPLAY"):
        tools.append(["wl-copy"])
    tools += [["xclip", "-selection", "clipboard"], ["xsel", "--clipboard", "--input"]]
    for tool in tools:
        binary = shutil.which(tool[0])
        if not binary:
            continue
        try:
            subprocess.run(
                [binary, *tool[1:]],
                input=text.encode(),
                timeout=3,
                check=False,
            )
            logger.info("Copied to clipboard: %s", text)
            return
        except (OSError, subprocess.TimeoutExpired) as exc:
            logger.warning("Clipboard tool %s failed: %s", tool[0], exc)
    logger.warning("No clipboard tool found (install wl-clipboard or xclip)")
