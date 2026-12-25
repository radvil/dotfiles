"""Command-line entry point (``neoscope <command>``).

Qt stays unimported here except for the ``daemon`` subcommand, so IPC
and config commands work without PyQt6 installed.
"""

import argparse
import json
import logging
import os
import shutil
import sys
from pathlib import Path

from .config import load_colorschemes, load_config, save_config
from .ipc import send_ipc

logger = logging.getLogger("neoscope")


def _format_bytes(size: int) -> str:
    if size < 1024:
        return f"{size} B"
    value = size / 1024
    unit = "KiB"
    if value >= 1024:
        value /= 1024
        unit = "MiB"
    text = f"{value:.1f}".removesuffix(".0")
    return f"{text} {unit}"


def _clear_cache() -> None:
    # Plugin hooks clear in-memory caches (e.g. currency rates)
    # and report bytes freed; also sweep on-disk color swatches
    # directly so this works when the daemon is not running.
    resp = send_ipc({"cmd": "clear_cache"})
    cleared = list(resp.get("cleared") or []) if resp.get("ok") else []
    sizes = dict(resp.get("sizes") or {}) if resp.get("ok") else {}
    swatch_dir = (
        Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
        / "neoscope-color-swatches"
    )
    local_size = 0
    if swatch_dir.exists():
        for path in swatch_dir.rglob("*"):
            try:
                if path.is_file():
                    local_size += path.stat().st_size
            except OSError:
                continue
    shutil.rmtree(swatch_dir, ignore_errors=True)
    if local_size and "color" not in sizes:
        sizes["color"] = local_size
        if "color" not in cleared:
            cleared.append("color")
    parts = [
        f"{name} ({_format_bytes(sizes[name])})" if name in sizes else name
        for name in cleared
    ]
    total = sum(sizes.values())
    summary = ", ".join(parts) if parts else "nothing cached"
    if resp.get("ok"):
        print(f"Cleared caches: {summary} — total {_format_bytes(total)} freed")
    else:
        print(
            f"Daemon not running; cleared local caches: {summary} "
            f"— total {_format_bytes(total)} freed"
        )


def main() -> None:
    parser = argparse.ArgumentParser(prog="neoscope")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("daemon")

    p_open = sub.add_parser("open")
    p_open.add_argument("seed", nargs="?", default="")

    p_toggle = sub.add_parser("toggle")
    p_toggle.add_argument("seed", nargs="?", default="")

    sub.add_parser("hide")
    sub.add_parser("reload")
    sub.add_parser("clear-cache")
    sub.add_parser("flush")
    sub.add_parser("list-colorschemes")
    sub.add_parser("commands")
    sub.add_parser("plugins")

    p_cmd = sub.add_parser("command")
    p_cmd.add_argument("name")
    p_cmd.add_argument("cmd_args", nargs="*", default=[])

    p_buf = sub.add_parser("buffer-key")
    p_buf.add_argument("key")

    p_cs = sub.add_parser("set-colorscheme")
    p_cs.add_argument("name")

    p_fs = sub.add_parser("follow-system")
    p_fs.add_argument("state", choices=["on", "off"])

    args = parser.parse_args()
    logging.basicConfig(level=logging.WARNING, format="%(levelname)s %(name)s: %(message)s")

    def ipc_or_exit(payload: dict) -> dict:
        resp = send_ipc(payload)
        if not resp.get("ok"):
            print(
                f"neoscope: {resp.get('error', 'IPC request failed')}",
                file=sys.stderr,
            )
            sys.exit(1)
        return resp

    if args.command == "daemon":
        from .daemon import run_daemon

        run_daemon()
    elif args.command == "list-colorschemes":
        from .plugins import load_plugins
        load_plugins(load_config())
        for name in load_colorschemes():
            print(name)
    elif args.command == "toggle":
        ipc_or_exit({"cmd": "toggle", "seed": args.seed})
    elif args.command == "set-colorscheme":
        name = args.name.lower()
        from .plugins import load_plugins
        from . import themes as _themes
        load_plugins(load_config())
        schemes = load_colorschemes()
        if name not in schemes:
            print(
                f"Unknown colorscheme '{name}'. Available: {', '.join(schemes)}",
                file=sys.stderr,
            )
            sys.exit(1)
        cfg = load_config()
        cfg["followSystem"] = False
        cfg["activeColorscheme"] = name
        save_config(cfg)
        # Config is saved; a stopped daemon picks it up on next start.
        if not send_ipc({"cmd": "reload_config"}).get("ok"):
            logger.warning("Daemon not running; colorscheme applies on next start")
        hook = _themes.get_theme_activation(name)
        if callable(hook):
            try:
                hook(name)
            except Exception as exc:  # noqa: BLE001
                logger.warning("Theme on_activate failed for %s: %s", name, exc)
        print(f"Colorscheme set to {name} (followSystem=false)")
    elif args.command == "follow-system":
        cfg = load_config()
        cfg["followSystem"] = args.state == "on"
        save_config(cfg)
        if not send_ipc({"cmd": "reload_config"}).get("ok"):
            logger.warning("Daemon not running; setting applies on next start")
        print(f"followSystem={cfg['followSystem']}")
    elif args.command == "open":
        ipc_or_exit({"cmd": "open", "seed": args.seed})
    elif args.command == "hide":
        ipc_or_exit({"cmd": "hide"})
    elif args.command == "reload":
        ipc_or_exit({"cmd": "reload_config"})
        print("Config and plugins reloaded")
    elif args.command == "clear-cache":
        _clear_cache()
    elif args.command == "commands":
        resp = ipc_or_exit({"cmd": "commands"})
        for item in resp.get("commands", []) or []:
            name = item.get("id", "")
            desc = item.get("description", "")
            plugin = item.get("plugin", "")
            label = f"{name} ({plugin})" if plugin else name
            print(f"{label}\t{desc}" if desc else label)
    elif args.command == "command":
        cmd_args = {}
        for token in args.cmd_args:
            if "=" in token:
                k, v = token.split("=", 1)
                cmd_args[k] = v
            else:
                cmd_args.setdefault("args", []).append(token)
        resp = ipc_or_exit({"cmd": "command", "name": args.name, "args": cmd_args})
        result = resp.get("result")
        if result is not None:
            if isinstance(result, (dict, list)):
                print(json.dumps(result, indent=2))
            else:
                print(result)
    elif args.command == "plugins":
        from .plugins import load_plugins
        cfg = load_config()
        plugins = load_plugins(cfg)
        for pid, plugin in plugins.items():
            manifest = plugin.get("manifest") or {}
            name = manifest.get("name", pid)
            ver = manifest.get("version", "")
            show = manifest.get("showWhen", "always")
            providers = plugin.get("search_providers") or []
            api = plugin.get("api")
            cmds = len(getattr(api, "commands", []) or [])
            actions = len(getattr(api, "actions", []) or [])
            kbs = len(getattr(api, "keybindings", []) or [])
            preview_providers = sum(1 for p in providers if isinstance(p, dict) and callable(p.get("preview")))
            parts = [f"{pid} - {name}"]
            if ver:
                parts[0] += f" v{ver}"
            meta = [f"showWhen={show}", f"providers={len(providers)}"]
            if preview_providers: meta.append(f"preview={preview_providers}")
            if cmds: meta.append(f"commands={cmds}")
            if actions: meta.append(f"actions={actions}")
            if kbs: meta.append(f"keybindings={kbs}")
            print(parts[0])
            print("  " + ", ".join(meta))
            for provider in providers:
                if not isinstance(provider, dict):
                    continue
                provider_id = str(provider.get("id") or pid)
                provider_show = str(provider.get("showWhen") or show)
                has_preview = "yes" if callable(provider.get("preview")) else "no"
                has_action = "yes" if callable(provider.get("handle_action")) else "no"
                print(
                    f"  provider {provider_id}: showWhen={provider_show}, "
                    f"preview={has_preview}, action={has_action}"
                )
    elif args.command == "buffer-key":
        ipc_or_exit({"cmd": "buffer_key", "key": args.key})
    elif args.command == "flush":
        ipc_or_exit({"cmd": "flush"})
