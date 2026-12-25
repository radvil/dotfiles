"""Minimal example plugin demonstrating QML UI slots (api 3).

Trigger: ``/slotdemo`` (or ``/slotdemo <text>``). Returns a single
result that carries payload text; the registered QML slots render it:
  - detail   : panel below results showing the payload
  - searchbar: frame overlay on the search pill
  - row      : small chip inside the result row

Both slots are display-only and receive read-only context
(result, payload, themePal, uiScale). On load/bind error the core
falls back to normal rendering and logs a warning.
See docs/plugin.md (QML UI slots) and docs/qml-slot-adr.md.
"""

def setup(api):
    api.register_ui_slot("detail", "detail.qml")
    api.register_ui_slot("searchbar", "searchbar.qml")
    api.register_ui_slot("row", "row.qml")


def search(query: str, ctx: dict) -> list[dict]:
    q = (query or "").strip()
    if not q.lower().startswith("/slotdemo"):
        return []
    text = q[len("/slotdemo"):].strip() or "hello from qml slot"
    return [{
        "title": "QML slot demo",
        "subtitle": f"payload: {text}  ·  detail+searchbar+row slots active",
        "payload": {"text": text},
    }]


def activate(payload: dict, ctx: dict, secondary: bool = False) -> None:
    # Display-only demo: no action on Enter.
    return None
