"""Emoji picker plugin for neo-search.

Triggers (explicit, like YouTube's prefix):
  - ``emoji <words>``  e.g. ``emoji fire``, ``emoji thumbs up``
  - ``:<shortcode>``   e.g. ``:rocket:``, ``:fire``

The index is generated from Python's ``unicodedata`` (symbol
codepoints in the emoji blocks) at import — no network, no bundled
data file. ZWJ sequences (👨‍💻 etc.) are out of scope for v1.

Enter copies the emoji; Alt+Enter copies its ``:shortcode:``.
See docs/plugin.md §9f.
"""

import logging
import os
import shutil
import subprocess
import unicodedata

logger = logging.getLogger("neo-search.plugin.emoji")

_RANGES = [
    (0x00A9, 0x00A9), (0x00AE, 0x00AE), (0x203C, 0x203C), (0x2049, 0x2049),
    (0x2122, 0x2122), (0x2139, 0x2139), (0x2194, 0x21AA), (0x231A, 0x231B),
    (0x23E9, 0x23F3), (0x23F8, 0x23FA), (0x24C2, 0x24C2), (0x25AA, 0x25AB),
    (0x25B6, 0x25B6), (0x25C0, 0x25C0), (0x25FB, 0x25FE), (0x2600, 0x26FF),
    (0x2700, 0x27BF), (0x2934, 0x2935), (0x2B05, 0x2B07), (0x2B1B, 0x2B1C),
    (0x2B50, 0x2B50), (0x2B55, 0x2B55), (0x3030, 0x3030), (0x303D, 0x303D),
    (0x3297, 0x3297), (0x3299, 0x3299), (0x1F000, 0x1FAFF),
]

# Extra short names whose Unicode names don't contain the natural
# search words. Alias entries rank by exact alias match.
_ALIASES = {
    "smile": "😄", "smiling": "😊", "laugh": "😂", "joy": "😂",
    "heart": "❤️", "thumbsup": "👍", "thumbsdown": "👎",
    "ok": "👌", "check": "✅", "star": "⭐", "moon": "🌙",
    "sun": "☀️", "coffee": "☕", "beer": "🍺", "pizza": "🍕",
}


def _slug(name: str) -> str:
    return "-".join(name.lower().split())


def _build_index() -> list[dict]:
    entries: list[dict] = []
    for alias, char in _ALIASES.items():
        entries.append(
            {"char": char, "name": alias, "slug": alias, "words": frozenset(alias.split())}
        )
    for lo, hi in _RANGES:
        for cp in range(lo, hi + 1):
            char = chr(cp)
            name = unicodedata.name(char, None)
            if not name or not unicodedata.category(char).startswith("S"):
                continue
            entries.append(
                {
                    "char": char,
                    "name": name.lower(),
                    "slug": _slug(name),
                    "words": frozenset(name.lower().split()),
                }
            )
    return entries


_INDEX = _build_index()


def _extract(query: str) -> str | None:
    q = query.strip()
    lowered = q.lower()
    if lowered.startswith("emoji "):
        return q[6:].strip()
    if lowered.startswith(":"):
        return q[1:].rstrip(":").strip()
    return None


def _score(entry: dict, phrase: str, terms: list[str]) -> int | None:
    name = entry["name"]
    if name == phrase or entry["slug"] == phrase:
        return 0
    if name.startswith(phrase):
        return 1
    if all(term in entry["words"] for term in terms):
        return 2
    if any(term in entry["words"] for term in terms):
        return 3
    return None


def search(query: str, ctx: dict) -> list[dict]:
    rest = _extract(query)
    if not rest:
        return []
    phrase = rest.lower().replace("_", " ").replace("-", " ").strip()
    if not phrase:
        return []
    terms = phrase.split()
    scored = []
    for entry in _INDEX:
        score = _score(entry, phrase, terms)
        if score is not None:
            scored.append((score, entry["name"], entry))
    scored.sort(key=lambda item: (item[0], item[1]))
    results = []
    for _score_value, _name, entry in scored[:12]:
        slug = entry["slug"]
        results.append(
            {
                "title": f'{entry["char"]} {entry["name"].title()}',
                "subtitle": "Emoji · Enter: copy emoji · Alt+Enter: copy shortcode",
                "icon": "emoji.svg",
                "payload": {"value": entry["char"], "code": f":{slug}:"},
            }
        )
    return results


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    value = str(payload.get("code" if secondary else "value", "")).strip()
    if value:
        _copy(value)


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
