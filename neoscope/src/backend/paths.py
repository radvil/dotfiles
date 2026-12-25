"""Filesystem locations shared by every backend module.

Computed once here (never from each module's own ``__file__``):

- ``CODE_DIR``: where the code lives (next to the ``neoscope`` entry).
- ``BASE_DIR``: the data root (config, colorschemes, plugins, ui),
  overridable via ``NEO_SCOPE_DIR`` for tests or alternative setups.
"""

import os
from pathlib import Path

CODE_DIR = Path(__file__).resolve().parent.parent
BASE_DIR = Path(os.environ.get("NEO_SCOPE_DIR", CODE_DIR))

SCHEME_DIR = BASE_DIR / "colorschemes"
CONFIG_PATH = BASE_DIR / "config.json"
PLUGINS_DIR = BASE_DIR / "plugins"
USER_CONFIG_DIR = Path.home() / ".config/neoscope"
USER_PLUGINS_DIR = USER_CONFIG_DIR / "plugins"
UI_DIR = BASE_DIR / "ui"

KDEGLOBALS_PATH = Path.home() / ".config/kdeglobals"
RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
SOCK_PATH = RUNTIME_DIR / "neoscope.sock"
BUFFER_PATH = RUNTIME_DIR / "neoscope-buffer"

DEFAULT_PALETTE = {
    "name": "system",
    "bg": "#1e1e2e",
    "surface": "#2a2b3d",
    "fg": "#cdd6f4",
    "muted": "#7f849c",
    "accent": "#89b4fa",
    "border": "#45475a",
}
