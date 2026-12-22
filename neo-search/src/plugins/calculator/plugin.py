"""Calculator plugin for neo-search.

Trigger (see docs/plugin.md §9b):
  - implicit: the query is a valid arithmetic expression containing an
    operator or a function call (``2+2``, ``sqrt(16)``), or
  - explicit: the query starts with ``=`` or ``calc `` (``=42``,
    ``calc 3*3``) — even a bare number then counts.
Plain numbers/words (``42``, ``hello``) never trigger it.

Activation copies to the clipboard:
  - primary   (Enter):     the formatted result, e.g. ``4``
  - secondary (Alt+Enter): ``sqrt(16) = 4``

Expressions are evaluated with a whitelist AST walker — never eval().
``^`` is accepted as power, ``%`` is modulo, ``log`` is natural log
(use ``log10`` for base 10).
"""

import ast
import logging
import math
import os
import shutil
import subprocess

logger = logging.getLogger("neo-search.plugin.calculator")

_MAX_EXPR_LEN = 200
_MAX_NODES = 100
_MAX_POW_EXPONENT = 64

_OPERATOR_CHARS = "+-*/%^×÷"
_FUNCTIONS = {
    "sqrt": math.sqrt,
    "sin": math.sin,
    "cos": math.cos,
    "tan": math.tan,
    "asin": math.asin,
    "acos": math.acos,
    "atan": math.atan,
    "atan2": math.atan2,
    "sinh": math.sinh,
    "cosh": math.cosh,
    "tanh": math.tanh,
    "ln": math.log,
    "log": math.log,
    "log10": math.log10,
    "log2": math.log2,
    "exp": math.exp,
    "abs": abs,
    "round": round,
    "ceil": math.ceil,
    "floor": math.floor,
    "min": min,
    "max": max,
}
_CONSTANTS = {"pi": math.pi, "tau": math.tau, "e": math.e}
_BINOPS = {
    ast.Add: lambda a, b: a + b,
    ast.Sub: lambda a, b: a - b,
    ast.Mult: lambda a, b: a * b,
    ast.Div: lambda a, b: a / b,
    ast.FloorDiv: lambda a, b: a // b,
    ast.Mod: lambda a, b: a % b,
    ast.Pow: lambda a, b: a**b,
}


def _extract(query: str) -> tuple[str, bool]:
    """Return (expression, explicit). Explicit = '=' or 'calc ' prefix."""
    q = query.strip()
    if q.startswith("="):
        return q[1:].strip(), True
    if q.lower().startswith("calc "):
        return q[5:].strip(), True
    return q, False


def _looks_like_math(expr: str) -> bool:
    if any(ch in expr for ch in _OPERATOR_CHARS):
        return True
    lowered = expr.lower()
    return any(f"{name}(" in lowered for name in _FUNCTIONS)


def search(query: str, ctx: dict) -> list[dict]:
    expr, explicit = _extract(query)
    if not expr or len(expr) > _MAX_EXPR_LEN:
        return []
    if not explicit and not _looks_like_math(expr):
        return []
    value = _evaluate(expr)
    if value is None:
        return []
    formatted = _format(value)
    if formatted is None:
        return []
    return [
        {
            "title": f"= {formatted}",
            "subtitle": f"{expr} · Enter: copy result · Alt+Enter: copy expression + result",
            "icon": "calculator.svg",
            "payload": {"expression": expr, "value": formatted},
        }
    ]


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    value = str(payload.get("value", "")).strip()
    if not value:
        return
    text = f"{payload.get('expression', '')} = {value}" if secondary else value
    _copy(text)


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


def _evaluate(expr: str) -> float | int | None:
    # Function/constant names are case-insensitive (SQRT == sqrt).
    normalized = expr.lower().replace("^", "**").replace("×", "*").replace("÷", "/")
    try:
        tree = ast.parse(normalized, mode="eval")
    except (SyntaxError, ValueError):
        return None
    if len(list(ast.walk(tree))) > _MAX_NODES:
        return None
    try:
        result = _eval_node(tree.body)
    except (ArithmeticError, ValueError, TypeError, OverflowError):
        return None
    if isinstance(result, bool) or not isinstance(result, (int, float)):
        return None
    if isinstance(result, float) and not math.isfinite(result):
        return None
    return result


def _eval_node(node: ast.AST) -> float | int:
    if isinstance(node, ast.Constant):
        if isinstance(node.value, bool) or not isinstance(node.value, (int, float)):
            raise TypeError("only numeric literals allowed")
        return node.value
    if isinstance(node, ast.BinOp) and type(node.op) in _BINOPS:
        left = _eval_node(node.left)
        right = _eval_node(node.right)
        if isinstance(node.op, ast.Pow) and abs(right) > _MAX_POW_EXPONENT:
            raise ArithmeticError("exponent too large")
        result = _BINOPS[type(node.op)](left, right)
        if isinstance(result, int) and result.bit_length() > 4096:
            raise ArithmeticError("result too large")
        if isinstance(result, complex):
            raise ArithmeticError("complex results unsupported")
        return result
    if isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.UAdd, ast.USub)):
        value = _eval_node(node.operand)
        return value if isinstance(node.op, ast.UAdd) else -value
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
        func = _FUNCTIONS.get(node.func.id)
        if func is None or node.keywords:
            raise TypeError("function not allowed")
        return func(*[_eval_node(arg) for arg in node.args])
    if isinstance(node, ast.Name) and node.id in _CONSTANTS:
        return _CONSTANTS[node.id]
    raise TypeError(f"unsupported expression element: {type(node).__name__}")


def _format(value: float) -> str | None:
    try:
        if isinstance(value, float) and value == 0:
            return "0"
        if float(value).is_integer() and abs(value) < 1e16:
            return str(int(value))
        text = f"{float(value):.10g}"
    except (OverflowError, ValueError):
        return None
    return text if text not in ("inf", "-inf", "nan") else None
