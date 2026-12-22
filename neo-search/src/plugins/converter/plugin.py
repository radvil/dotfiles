"""Unit converter plugin for neo-search (units + currency).

Triggers (see docs/plugin.md §9c):
  - units:    ``<number> <unit> [to|in <unit>]`` — ``100 km to miles``,
              ``72f``, ``5 kg`` (sensible default partner when omitted);
              bare pairs (``feet to meters``) default the amount to 1
  - currency: ``<amount> <CODE> [to|in <CODE>]``, code-first and
              symbol forms — ``1000000 IDR to USD``, ``USD 50 to IDR``,
              ``$50 to IDR``, ``50rb IDR`` (rb/ribu ×10³, jt/juta ×10⁶).
              No target → ``options.defaultCurrency`` (USD), or IDR
              when the source is already USD.

Units are static constants (offline). Currency rates are fetched in
a background thread, cached in memory, and refreshed hourly;
``search()`` only ever reads the cache. With no cache, currency
results are suppressed while unit conversions keep working.

Activation copies to the clipboard: Enter copies ``<value> <unit>``,
Alt+Enter copies the full equation (``100 km = 62.13711922 mi``).
"""

import json
import logging
import math
import os
import re
import shutil
import subprocess
import threading
import time
import urllib.request

logger = logging.getLogger("neo-search.plugin.converter")

# --- static unit tables: token -> (category, factor to category base) ---
_FACTORS: dict[str, tuple[str, float]] = {}


def _register(category: str, table: dict[str, float]) -> None:
    for token, factor in table.items():
        _FACTORS[token] = (category, factor)


_register("length", {
    "mm": 1e-3, "millimeter": 1e-3, "millimeters": 1e-3,
    "millimetre": 1e-3, "millimetres": 1e-3,
    "cm": 1e-2, "centimeter": 1e-2, "centimeters": 1e-2,
    "centimetre": 1e-2, "centimetres": 1e-2,
    "m": 1.0, "meter": 1.0, "meters": 1.0, "metre": 1.0, "metres": 1.0,
    "km": 1e3, "kilometer": 1e3, "kilometers": 1e3,
    "kilometre": 1e3, "kilometres": 1e3,
    "in": 0.0254, "inch": 0.0254, "inches": 0.0254,
    "ft": 0.3048, "foot": 0.3048, "feet": 0.3048,
    "yd": 0.9144, "yard": 0.9144, "yards": 0.9144,
    "mi": 1609.344, "mile": 1609.344, "miles": 1609.344,
})
_register("mass", {
    "mg": 1e-6, "milligram": 1e-6, "milligrams": 1e-6,
    "g": 1e-3, "gram": 1e-3, "grams": 1e-3,
    "kg": 1.0, "kilogram": 1.0, "kilograms": 1.0,
    "oz": 0.028349523125, "ounce": 0.028349523125, "ounces": 0.028349523125,
    "lb": 0.45359237, "lbs": 0.45359237, "pound": 0.45359237, "pounds": 0.45359237,
})
_register("volume", {
    "ml": 1e-3, "milliliter": 1e-3, "milliliters": 1e-3,
    "millilitre": 1e-3, "millilitres": 1e-3,
    "l": 1.0, "liter": 1.0, "liters": 1.0, "litre": 1.0, "litres": 1.0,
    "floz": 0.0295735295625,
    "gal": 3.785411784, "gallon": 3.785411784, "gallons": 3.785411784,
})
_register("data", {
    "b": 1.0, "byte": 1.0, "bytes": 1.0,
    "kb": 1e3, "kilobyte": 1e3, "kilobytes": 1e3,
    "mb": 1e6, "megabyte": 1e6, "megabytes": 1e6,
    "gb": 1e9, "gigabyte": 1e9, "gigabytes": 1e9,
    "tb": 1e12, "terabyte": 1e12, "terabytes": 1e12,
})
# Bits: exact-case tokens only (Mb = megabit, distinct from MB = megabyte).
_register("data", {
    "Kb": 125.0, "Mb": 125_000.0, "Gb": 125_000_000.0, "Tb": 125_000_000_000.0,
})
_register("time", {
    "ms": 1e-3, "millisecond": 1e-3, "milliseconds": 1e-3,
    "s": 1.0, "sec": 1.0, "secs": 1.0, "second": 1.0, "seconds": 1.0,
    "min": 60.0, "mins": 60.0, "minute": 60.0, "minutes": 60.0,
    "h": 3600.0, "hr": 3600.0, "hrs": 3600.0, "hour": 3600.0, "hours": 3600.0,
    "d": 86400.0, "day": 86400.0, "days": 86400.0,
    "wk": 604800.0, "week": 604800.0, "weeks": 604800.0,
})

# Sensible partner when no target given (canonical token per source token).
_DEFAULT_PARTNER = {
    "mm": "in", "cm": "in", "m": "ft", "km": "mi", "in": "cm", "ft": "m",
    "yd": "m", "mi": "km",
    "mg": "g", "g": "oz", "kg": "lb", "oz": "g", "lb": "kg",
    "ml": "floz", "l": "gal", "floz": "ml", "gal": "l",
    "b": "kb", "kb": "mb", "mb": "gb", "gb": "tb", "tb": "gb",
    "Kb": "b", "Mb": "Kb", "Gb": "Mb", "Tb": "Gb",
    "ms": "s", "s": "min", "min": "h", "h": "day", "d": "h", "wk": "day",
}
_CATEGORY_BASE = {
    "length": "m", "mass": "kg", "volume": "l", "data": "b", "time": "s",
}
# Canonical token -> display symbol.
_DISPLAY = {
    "c": "°C", "f": "°F", "k": "K",
    "in": "in", "ft": "ft", "yd": "yd", "mi": "mi",
}
_TEMP_TOKENS = {"c", "celsius", "°c", "f", "fahrenheit", "°f", "k", "kelvin"}

# --- currency ---
_COMMON_CODES = {
    "USD", "IDR", "EUR", "GBP", "JPY", "AUD", "SGD", "MYR", "THB", "CNY",
    "KRW", "INR", "CAD", "CHF", "NZD", "HKD", "AED", "SAR", "QAR",
    "PHP", "VND", "TWD", "PLN", "SEK", "NOK", "DKK", "TRY", "ZAR",
}
_SYMBOLS = {"$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "rp": "IDR"}
_DEFAULT_RATES_URL = "https://open.er-api.com/v6/latest/USD"

_RATES: dict[str, float] | None = None
_RATES_AT = 0.0
_RATES_STARTED = False
_RATES_LOCK = threading.Lock()
_RATES_URL = _DEFAULT_RATES_URL


def _store_rates(rates: dict[str, float]) -> None:
    global _RATES, _RATES_AT
    with _RATES_LOCK:
        _RATES = rates
        _RATES_AT = time.time()

_AMOUNT = r"\d[\d.,]*"
_MULTIPLIER = r"(?:rb|ribu|jt|juta|k)?"
_UNIT_RE = re.compile(
    rf"^\s*(?P<amount>{_AMOUNT})\s*(?P<unit>[A-Za-z°]+)"
    rf"(?:\s*(?i:to|in)\s+(?P<target>[A-Za-z°]+))?\s*$"
)
# Bare pair without an amount defaults to 1: "feet to meters", "km to miles".
_BARE_PAIR_RE = re.compile(
    r"^\s*(?P<unit>[A-Za-z°]+)\s+(?i:to|in)\s+(?P<target>[A-Za-z°]+)\s*$"
)
_CUR_AFTER_RE = re.compile(
    rf"^\s*(?P<amount>{_AMOUNT}{_MULTIPLIER})\s*"
    rf"(?P<from>[a-z]{{3}})(?:\s*(?:to|in)\s+(?P<to>[a-z]{{3}}))?\s*$"
)
_CUR_BEFORE_RE = re.compile(
    rf"^\s*(?P<from>[a-z]{{3}}|[$€£¥]|rp)\s*"
    rf"(?P<amount>{_AMOUNT}{_MULTIPLIER})"
    rf"(?:\s*(?:to|in)\s+(?P<to>[a-z]{{3}}|[$€£¥]|rp))?\s*$"
)
# Bare pair without an amount defaults to 1 (rate lookup): "USD to IDR".
_CUR_PAIR_RE = re.compile(
    r"^\s*(?P<from>[a-z]{3})\s+(?:to|in)\s+(?P<to>[a-z]{3})\s*$"
)


def _parse_amount(token: str) -> float | None:
    """Parse plain/US/Indonesian-formatted amounts + rb/jt/k suffixes."""
    token = token.strip().lower()
    multiplier = 1.0
    for suffix, mult in (
        ("ribu", 1e3), ("rb", 1e3), ("juta", 1e6), ("jt", 1e6), ("k", 1e3),
    ):
        if token.endswith(suffix) and len(token) > len(suffix):
            multiplier = mult
            token = token[: -len(suffix)]
            break
    if not token or not any(ch.isdigit() for ch in token):
        return None
    try:
        if "," in token and "." in token:
            # Last separator is the decimal one (1.000,50 or 1,000.50).
            if token.rfind(",") > token.rfind("."):
                value = float(token.replace(".", "").replace(",", "."))
            else:
                value = float(token.replace(",", ""))
        elif re.fullmatch(r"\d{1,3}([.,]\d{3})+", token):
            value = float(token.replace(",", "").replace(".", ""))  # 1.000.000
        elif "," in token:
            value = float(token.replace(",", ".")) if token.count(",") == 1 else float(token.replace(",", ""))
        else:
            value = float(token)
    except ValueError:
        return None
    return value * multiplier


def _format_number(value: float) -> str | None:
    try:
        if value == 0:
            return "0"
        if float(value).is_integer() and abs(value) < 1e16:
            return str(int(value))
        return f"{float(value):.10g}"
    except (OverflowError, ValueError):
        return None


_CANONICAL = {
    "mm", "cm", "m", "km", "in", "ft", "yd", "mi",
    "mg", "g", "kg", "oz", "lb",
    "ml", "l", "floz", "gal",
    "b", "kb", "mb", "gb", "tb", "Kb", "Mb", "Gb", "Tb",
    "ms", "s", "min", "h", "d", "wk",
}
# Long names registered above collapse to their abbreviation (matched
# by unique factor within the category).
def _build_aliases() -> dict[str, str]:
    aliases: dict[str, str] = {}
    for token, value in _FACTORS.items():
        if token in _CANONICAL:
            continue
        for abbr in _CANONICAL:
            if _FACTORS.get(abbr) == value:
                aliases[token] = abbr
                break
    return aliases


_ALIASES = _build_aliases()
_FACTORS = {t: v for t, v in _FACTORS.items() if t in _CANONICAL}


def _canonical_unit(token: str, category: str | None = None) -> str | None:
    """Resolve a unit token to its canonical abbreviation."""
    raw = token.strip()
    if raw in _FACTORS:  # exact-case hits: Mb/Gb/... (bits) vs MB/mb (bytes)
        return raw
    t = raw.lower()
    if t in ("c", "°c", "celsius"):
        return "c"
    if t in ("f", "°f", "fahrenheit"):
        return "f"
    if t in ("k", "kelvin"):
        return "k"
    if t in _FACTORS:
        return t
    return _ALIASES.get(t)


def _convert_temp(value: float, src: str, dst: str) -> float:
    def to_celsius(v: float, u: str) -> float:
        if u == "f":
            return (v - 32) * 5 / 9
        if u == "k":
            return v - 273.15
        return v

    celsius = to_celsius(value, src)
    if dst == "f":
        return celsius * 9 / 5 + 32
    if dst == "k":
        return celsius + 273.15
    return celsius


def _fetch_rates(url: str) -> dict[str, float]:
    request = urllib.request.Request(
        url, headers={"User-Agent": "neo-search-converter/1.0"}
    )
    with urllib.request.urlopen(request, timeout=5) as response:  # fixed https API
        data = json.loads(response.read().decode("utf-8"))
    rates = data.get("rates") if isinstance(data, dict) else None
    if not isinstance(rates, dict) or not rates:
        raise ValueError("unexpected rates payload")
    return {str(k).upper(): float(v) for k, v in rates.items() if _is_number(v)}


def _is_number(v: object) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _refresh_loop(url: str, interval: float) -> None:
    while True:
        try:
            rates = _fetch_rates(url)
        except Exception as exc:  # noqa: BLE001 - background refresh, keep serving cache
            logger.warning("Currency rate fetch failed: %s", exc)
            time.sleep(300)
            continue
        _store_rates(rates)
        logger.info("Currency rates refreshed (%d currencies)", len(rates))
        time.sleep(interval)


def _fetch_once(url: str) -> None:
    try:
        _store_rates(_fetch_rates(url))
    except Exception as exc:  # noqa: BLE001 - best-effort refetch after clear
        logger.warning("Currency rate fetch failed: %s", exc)


def clear_cache() -> int:
    """Drop cached rates and refetch in the background; return approx. bytes dropped."""
    global _RATES, _RATES_AT
    with _RATES_LOCK:
        dropped = len(json.dumps(_RATES).encode()) if _RATES else 0
        _RATES = None
        _RATES_AT = 0.0
    threading.Thread(target=_fetch_once, args=(_RATES_URL,), daemon=True).start()
    return dropped


def _ensure_rates(options: dict) -> None:
    global _RATES_STARTED, _RATES_URL
    if _RATES_STARTED:
        return
    with _RATES_LOCK:
        if _RATES_STARTED:
            return
        _RATES_STARTED = True
    url = str(options.get("ratesUrl") or _DEFAULT_RATES_URL)
    _RATES_URL = url
    try:
        interval = float(options.get("refreshSeconds") or 3600)
    except (TypeError, ValueError):
        interval = 3600.0
    threading.Thread(target=_refresh_loop, args=(url, interval), daemon=True).start()


def _currency_enabled(ctx: dict) -> bool:
    options = ctx.get("options") or {}
    config = ctx.get("config") or {}
    if isinstance(config, dict) and "currency" in config:
        return bool(config["currency"])
    if isinstance(options, dict) and "currency" in options:
        return bool(options["currency"])
    return True


def _code(token: str) -> str | None:
    t = token.strip().lower()
    if t in _SYMBOLS:
        return _SYMBOLS[t]
    code = t.upper()
    return code if code in _COMMON_CODES or (_RATES and code in _RATES) else None


def _parse_currency(query: str) -> tuple[float, str, str | None] | None:
    q = query.strip().lower()
    m = _CUR_AFTER_RE.match(q)
    if m:
        from_code = _code(m.group("from"))
        amount = _parse_amount(m.group("amount"))
        if from_code and amount is not None:
            to_token = m.group("to")
            return amount, from_code, (_code(to_token) if to_token else None)
    m = _CUR_BEFORE_RE.match(q)
    if m:
        from_code = _code(m.group("from"))
        amount = _parse_amount(m.group("amount"))
        if from_code and amount is not None:
            to_token = m.group("to")
            return amount, from_code, (_code(to_token) if to_token else None)
    # No amount: "USD to IDR" means 1 USD (explicit pair only —
    # bare unit words like "feet to meters" stay unmatched).
    m = _CUR_PAIR_RE.match(q)
    if m:
        from_code = _code(m.group("from"))
        to_code = _code(m.group("to"))
        if from_code and to_code:
            return 1.0, from_code, to_code
    return None


def _format_money(value: float) -> str | None:
    """Money can be < 1 (1 IDR ≈ $0.0000625) — avoid exponent form."""
    if value == 0:
        return "0"
    if abs(value) >= 1:
        return _format_number(value)
    return f"{value:.10f}".rstrip("0").rstrip(".") or "0"


def _currency_result(query: str, ctx: dict) -> dict | None:
    if not _currency_enabled(ctx):
        return None
    parsed = _parse_currency(query)
    if parsed is None:
        return None
    amount, from_code, to_code = parsed
    options = ctx.get("options") or {}
    default_target = str(options.get("defaultCurrency") or "USD").upper()
    to_code = to_code or ("IDR" if from_code == "USD" else default_target)
    if to_code == from_code:
        return None
    if not _RATES:
        _ensure_rates(options if isinstance(options, dict) else {})
        if not _RATES:
            return None
    with _RATES_LOCK:
        rates = dict(_RATES) if _RATES else {}
        rates_at = _RATES_AT
    if from_code not in rates or to_code not in rates:
        return None
    try:
        converted = amount * rates[to_code] / rates[from_code]
    except (ZeroDivisionError, OverflowError):
        return None
    converted_str = _format_money(converted)
    amount_str = _format_number(amount)
    if converted_str is None or amount_str is None:
        return None
    age_days = (time.time() - rates_at) / 86400 if rates_at else 999
    stale = f" · rates cached {age_days:.0f}d ago" if age_days > 1 else ""
    full = f"{amount_str} {from_code} = {converted_str} {to_code}"
    return {
        "title": full,
        "subtitle": f"Currency{stale} · Enter: copy result · Alt+Enter: copy full",
        "icon": "converter.svg",
        "payload": {"value": f"{converted_str} {to_code}", "full": full},
    }


def _unit_result(query: str) -> dict | None:
    # Original case preserved: Mb (megabit) != MB (megabyte).
    m = _UNIT_RE.match(query.strip())
    if m:
        amount = _parse_amount(m.group("amount"))
        if amount is None:
            return None
        src_token = m.group("unit")
        dst_token = m.group("target")
    else:
        bare = _BARE_PAIR_RE.match(query.strip())
        if not bare:
            return None
        amount = 1.0
        src_token = bare.group("unit")
        dst_token = bare.group("target")

    if src_token.lower().lstrip("°") in _TEMP_TOKENS or src_token.lower() in ("°c", "°f"):
        src = _canonical_unit(src_token)
        dst = _canonical_unit(dst_token) if dst_token else None
        if src is None or (dst_token and (dst is None or dst not in ("c", "f", "k"))):
            return None
        dst = dst or ("f" if src == "c" else "c")
        if dst == src:
            return None
        converted = _convert_temp(amount, src, dst)
        src_disp, dst_disp = _DISPLAY[src], _DISPLAY[dst]
    else:
        src = _canonical_unit(src_token)
        if src is None or src not in _FACTORS:
            return None
        category, src_factor = _FACTORS[src]
        if dst_token:
            dst = _canonical_unit(dst_token, category)
            if dst is None or dst not in _FACTORS or _FACTORS[dst][0] != category:
                return None
        else:
            dst = _DEFAULT_PARTNER.get(src) or _CATEGORY_BASE[category]
        if dst == src:
            return None
        converted = amount * src_factor / _FACTORS[dst][1]
        src_disp = _DISPLAY.get(src, src)
        dst_disp = _DISPLAY.get(dst, dst)

    if not math.isfinite(converted):
        return None
    amount_str = _format_number(amount)
    converted_str = _format_number(converted)
    if amount_str is None or converted_str is None:
        return None
    full = f"{amount_str} {src_disp} = {converted_str} {dst_disp}"
    return {
        "title": full,
        "subtitle": "Converter · Enter: copy result · Alt+Enter: copy full",
        "icon": "converter.svg",
        "payload": {"value": f"{converted_str} {dst_disp}", "full": full},
    }


def search(query: str, ctx: dict) -> list[dict]:
    if not query.strip():
        return []
    result = _currency_result(query, ctx)
    if result is None:
        result = _unit_result(query)
    return [result] if result else []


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
