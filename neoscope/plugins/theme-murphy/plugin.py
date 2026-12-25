"""Lovi Murphy theme plugin.

Registers the "lovi-murphy" colorscheme through the backend theme API.
On activation: applies mapped wallpaper (if present) and reloads Lovi
variant "murphy" in all running interactive nvim instances.

Config (optional, in neoscope config.json):
  "plugins": { "theme-murphy": { "nvimReloadCommand": "LoviReload murphy" } }
Placeholders: {variant}, {name}
"""

import glob
import os
import shutil
import subprocess

THEME = {
        "name": "lovi-murphy",
        "bg": "#1B2333",
        "surface": "#3B4A64",
        "fg": "#DDE7EF",
        "muted": "#3B4A64",
        "accent": "#658DC0",
        "border": "#78869B"
    }
WALLPAPER = None
LOVI_VARIANT = "murphy"
DEFAULT_NVIM_RELOAD_COMMAND = "LoviReload {variant}"


def _is_interactive_nvim(sock: str) -> bool:
    # socket name: nvim.{pid}.0
    base = os.path.basename(sock)
    parts = base.split(".")
    if len(parts) < 3:
        return True
    pid = parts[1]
    if not pid.isdigit():
        return True
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            cmd = f.read().decode(errors="ignore")
    except OSError:
        return False
    # skip headless/non-interactive instances
    return "--headless" not in cmd


def _reload_nvim_instances(command: str) -> None:
    nvim = shutil.which("nvim")
    if not nvim or not command:
        return
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    expr = f"execute('{command}')"
    for sock in sorted(glob.glob(os.path.join(runtime, "nvim.*.0"))):
        if not os.path.exists(sock):
            continue
        if not _is_interactive_nvim(sock):
            continue
        try:
            subprocess.Popen(
                [nvim, "--server", sock, "--remote-expr", expr],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except OSError:
            continue


def setup(api):
    options = api.options if isinstance(getattr(api, "options", None), dict) else {}
    template = options.get("nvimReloadCommand") or DEFAULT_NVIM_RELOAD_COMMAND
    command = str(template).replace("{variant}", LOVI_VARIANT).replace("{name}", "lovi-murphy")

    def _on_activate(_name: str) -> None:
        # Wallpaper (mapped variants only), guarded.
        if WALLPAPER and os.path.isfile(WALLPAPER):
            exe = shutil.which("plasma-apply-wallpaperimage")
            if exe:
                subprocess.Popen(
                    [exe, WALLPAPER],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                )

        _reload_nvim_instances(command)

    api.register_theme("lovi-murphy", THEME, on_activate=_on_activate)
