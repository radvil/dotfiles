"""Qt/QML daemon: ``Backend`` (IPC server + QML slots) and the icon provider.

PyQt6 is imported lazily inside the functions so this module can be
imported by CLI-only code paths without Qt installed.
"""

import json
import logging
import os
import shlex
import socket
import subprocess
import sys
import threading
import time
from urllib.parse import unquote

from .config import save_config
from .palette import read_kde_palette
from .paths import (
    BUFFER_PATH,
    KDEGLOBALS_PATH,
    RUNTIME_DIR,
    SOCK_PATH,
    UI_DIR,
)
from .plugins import (
    _normalize_plugin_result,
    _plugin_config_section,
)
from .runtime import resolve_runtime

logger = logging.getLogger("neoscope")


def _load_daemon_classes():
    """Import PyQt6 and define the daemon classes.

    Deferred so CLI-only commands (list-colorschemes, set-colorscheme,
    IPC clients) work without PyQt6 installed.
    """
    from PyQt6.QtCore import QObject, QSize, QTimer, pyqtSignal, pyqtSlot
    from PyQt6.QtGui import QIcon, QImage
    from PyQt6.QtQuick import QQuickImageProvider

    class ThemeIconProvider(QQuickImageProvider):
        def __init__(self):
            super().__init__(QQuickImageProvider.ImageType.Image)

        def _resolve_icon(self, icon_name: str) -> QIcon:
            if icon_name:
                if os.path.exists(icon_name):
                    icon = QIcon(icon_name)
                else:
                    icon = QIcon.fromTheme(icon_name)
                if not icon.isNull():
                    return icon
            # Unknown/missing icon: fall back to a generic app icon
            # instead of returning a blank (invisible) image.
            for fallback in ("application-x-executable", "image-missing"):
                icon = QIcon.fromTheme(fallback)
                if not icon.isNull():
                    return icon
            return QIcon()

        def requestImage(
            self, id: str | None, requestedSize: QSize
        ) -> tuple[QImage, QSize]:
            # QML percent-encodes the icon (encodeURIComponent), so
            # absolute paths arrive as %2F... — decode before resolving.
            icon_name = unquote((id or "").split("?", 1)[0])
            w = requestedSize.width() if requestedSize.width() > 0 else 48
            h = requestedSize.height() if requestedSize.height() > 0 else 48
            img = QImage(w, h, QImage.Format.Format_ARGB32)
            img.fill(0)
            icon = self._resolve_icon(icon_name)
            if icon.isNull():
                return img, QSize(w, h)
            pixmap = icon.pixmap(w, h)
            if pixmap.isNull():
                return img, QSize(w, h)
            out = pixmap.toImage().convertToFormat(QImage.Format.Format_ARGB32)
            return out, out.size()

    class Backend(QObject):
        paletteChanged = pyqtSignal()
        queryInjected = pyqtSignal(str, bool)  # text, submit
        visibilityChanged = pyqtSignal(bool)

        def __init__(self):
            super().__init__()
            # Resolve plugins + merged config + registries before UI wiring.
            self.rt = resolve_runtime(load_apps=True)
            self.config = self.rt.config
            self.apps = self.rt.apps
            self.plugins = self.rt.plugins
            self.schemes = self.rt.schemes
            self._system_palette = read_kde_palette()
            self._visible = False
            self._buffer = ""
            self._submit_pending = False
            self._version = 0
            self._stop = False
            self._buf_timer = QTimer(self)
            self._buf_timer.setSingleShot(True)
            self._buf_timer.timeout.connect(self.flush_buffer)
            threading.Thread(target=self._watch_kdeglobals, daemon=True).start()
            threading.Thread(target=self._serve_ipc, daemon=True).start()

        def _watch_kdeglobals(self):
            last_mtime = KDEGLOBALS_PATH.stat().st_mtime if KDEGLOBALS_PATH.exists() else 0
            while not self._stop:
                time.sleep(0.8)
                if not KDEGLOBALS_PATH.exists():
                    continue
                mtime = KDEGLOBALS_PATH.stat().st_mtime
                if mtime != last_mtime:
                    last_mtime = mtime
                    self._system_palette = read_kde_palette()
                    if self.config.get("followSystem", True):
                        self.paletteChanged.emit()

        def _serve_ipc(self):
            RUNTIME_DIR.mkdir(parents=True, exist_ok=True)
            if SOCK_PATH.exists():
                # Don't hijack a live daemon's socket; only clear stale ones.
                try:
                    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as probe:
                        probe.settimeout(0.3)
                        probe.connect(str(SOCK_PATH))
                    logger.error("Another neoscope daemon is already running")
                    return
                except OSError:
                    SOCK_PATH.unlink(missing_ok=True)
            srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                srv.bind(str(SOCK_PATH))
            except OSError as exc:
                logger.error("Failed to bind IPC socket %s: %s", SOCK_PATH, exc)
                srv.close()
                return
            srv.listen(16)
            srv.settimeout(0.5)
            try:
                while not self._stop:
                    try:
                        conn, _ = srv.accept()
                    except TimeoutError:
                        continue
                    except OSError:
                        break
                    with conn:
                        raw = conn.recv(8192).decode("utf-8", errors="replace").strip()
                        if not raw:
                            continue
                        try:
                            msg = json.loads(raw)
                        except json.JSONDecodeError:
                            msg = {}
                        resp = self._handle_ipc(msg)
                        conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))
            finally:
                srv.close()
                SOCK_PATH.unlink(missing_ok=True)

        def _handle_ipc(self, msg: dict) -> dict:
            cmd = msg.get("cmd")
            if cmd == "reload_config":
                # Re-resolve plugins + merged config (apps unchanged).
                self.rt = resolve_runtime(load_apps=False)
                self.config = self.rt.config
                self.plugins = self.rt.plugins
                self.schemes = self.rt.schemes
                self.paletteChanged.emit()
                return {"ok": True}
            if cmd == "clear_cache":
                cleared = []
                sizes: dict[str, int] = {}
                for plugin_id, plugin in self.plugins.items():
                    hook = getattr(plugin["module"], "clear_cache", None)
                    if not callable(hook):
                        continue
                    try:
                        freed = hook()
                        cleared.append(plugin_id)
                        if isinstance(freed, int) and not isinstance(freed, bool):
                            sizes[plugin_id] = freed
                    except Exception as exc:  # noqa: BLE001 - isolate plugins
                        logger.warning(
                            "Plugin %s clear_cache failed: %s", plugin_id, exc
                        )
                return {"ok": True, "cleared": cleared, "sizes": sizes}
            if cmd == "commands":
                return {
                    "ok": True,
                    "commands": [
                        {
                            "id": c.get("id", ""),
                            "plugin": c.get("plugin", ""),
                            "description": c.get("description", ""),
                        }
                        for c in self.rt.commands.values()
                    ],
                }
            if cmd == "command":
                name = msg.get("name")
                if not isinstance(name, str) or not name:
                    return {"ok": False, "error": "missing command name"}
                entry = self.rt.commands.get(name)
                if not isinstance(entry, dict) or not callable(entry.get("handler")):
                    return {"ok": False, "error": f"unknown command: {name}"}
                args = msg.get("args") if isinstance(msg.get("args"), dict) else {}
                ctx = {"config": self.config, "plugins": list(self.plugins.keys())}
                try:
                    result = entry["handler"](args, ctx)
                except Exception as exc:  # noqa: BLE001 - isolate plugins
                    logger.warning("Command %s failed: %s", name, exc)
                    return {"ok": False, "error": str(exc)}
                if isinstance(result, dict):
                    return {"ok": True, "result": result}
                return {"ok": True, "result": result}
            if cmd == "open":
                seed = msg.get("seed", "")
                self._visible = True
                self.visibilityChanged.emit(True)
                if seed:
                    self.queryInjected.emit(seed, False)
                return {"ok": True}
            if cmd == "toggle":
                if self._visible:
                    self._visible = False
                    self._buffer = ""
                    self._submit_pending = False
                    self.visibilityChanged.emit(False)
                else:
                    seed = msg.get("seed", "")
                    self._visible = True
                    self.visibilityChanged.emit(True)
                    if seed:
                        self.queryInjected.emit(seed, False)
                return {"ok": True, "visible": self._visible}
            if cmd == "hide":
                self._visible = False
                self._buffer = ""
                self._submit_pending = False
                self.visibilityChanged.emit(False)
                return {"ok": True}
            if cmd == "buffer_key":
                key = msg.get("key", "")
                if not self._visible:
                    self._visible = True
                    self.visibilityChanged.emit(True)
                self._apply_buffered_key(key)
                timeout_ms = int(self.config.get("bufferTimeoutMs", 2000))
                QTimer.singleShot(0, lambda t=timeout_ms: self._buf_timer.start(t))
                return {"ok": True, "version": self._version, "buffer": self._buffer}
            if cmd == "flush":
                QTimer.singleShot(0, self.flush_buffer)
                return {"ok": True, "version": self._version}
            return {"ok": False, "error": "unknown cmd"}

        def _apply_buffered_key(self, key: str):
            if key == "Escape":
                self._buffer = ""
                self._submit_pending = False
                self._visible = False
                self.visibilityChanged.emit(False)
                return
            if key == "Backspace":
                self._buffer = self._buffer[:-1]
                self._version += 1
            elif key == "Return":
                self._submit_pending = True
                self._version += 1
            elif len(key) == 1 and (key.isalnum() or key in " -."):
                self._buffer += key
                self._version += 1
            try:
                BUFFER_PATH.write_text(self._buffer, encoding="utf-8")
            except OSError as exc:
                logger.warning("Failed to write buffer file: %s", exc)

        @pyqtSlot()
        def flush_buffer(self):
            self._buf_timer.stop()
            text = self._buffer
            submit = self._submit_pending
            self._buffer = ""
            self._submit_pending = False
            if text or submit:
                self.queryInjected.emit(text, submit)

        @pyqtSlot()
        def notifyHidden(self):
            self._visible = False
            self._buffer = ""
            self._submit_pending = False

        @pyqtSlot(result="QVariantMap")
        def currentPalette(self):
            if self.config.get("followSystem", True):
                return self._system_palette
            name = self.config.get("activeColorscheme", "tokyonight").lower()
            return self.schemes.get(name, self._system_palette)

        @pyqtSlot(result="bool")
        def followSystem(self):
            return bool(self.config.get("followSystem", True))

        @pyqtSlot(result="QString")
        def searchPosition(self):
            # user config wins over plugin layout hints
            if isinstance(self.config.get("searchPosition"), str):
                return str(self.config.get("searchPosition"))
            hint = self.rt.layout_hints.get("searchPosition")
            return str(hint) if isinstance(hint, str) else "center"

        @pyqtSlot(result="QVariantMap")
        def layoutHints(self):
            merged = dict(self.rt.layout_hints)
            # explicit config keys override hints
            for key in ("searchPosition", "maxResults"):
                if key in self.config:
                    merged[key] = self.config[key]
            return merged

        @pyqtSlot(bool)
        def setFollowSystem(self, enabled: bool):
            self.config["followSystem"] = bool(enabled)
            save_config(self.config)
            self.paletteChanged.emit()

        @pyqtSlot(result="QString")
        def activeColorscheme(self):
            return self.config.get("activeColorscheme", "tokyonight")

        @pyqtSlot(result="QStringList")
        def colorschemeNames(self):
            return list(self.schemes.keys())

        @pyqtSlot(int)
        def cycleColorscheme(self, delta: int):
            names = self.colorschemeNames()
            if not names:
                return
            cur = self.activeColorscheme().lower()
            idx = names.index(cur) if cur in names else 0
            self.config["followSystem"] = False
            self.config["activeColorscheme"] = names[(idx + delta) % len(names)]
            save_config(self.config)
            self.paletteChanged.emit()

        @pyqtSlot(str, result="QVariantList")
        def search(self, query: str):
            # Apps match case-insensitively; plugins receive the
            # original case (data units: MB megabyte vs Mb megabit).
            raw_q = query.strip()
            q = raw_q.lower()
            if not q:
                return []
            limit = int(self.config.get("maxResults", 10))
            scored = []
            for app in self.apps:
                nl = app["name"].lower()
                exec_l = app["exec"].lower()
                if nl.startswith(q):
                    scored.append((0, app))
                elif q in nl:
                    scored.append((1, app))
                elif q in exec_l:
                    scored.append((2, app))
            scored.sort(key=lambda x: (x[0], x[1]["name"].lower()))
            results = [
                {
                    "kind": "app",
                    "plugin": "",
                    "title": app["name"],
                    "subtitle": app["exec"],
                    "icon": app["icon"],
                    "searchBarIcon": "",
                    "payload": {"exec": app["exec"]},
                }
                for _score, app in scored[:limit]
            ]
            # Plugin results follow app results. Search providers are
            # resolved before UI (runtime): always-visible first, then
            # no_results fallbacks (only when nothing matched yet).
            for provider in self.rt.search_providers:
                plugin = provider["plugin"]
                manifest = provider["manifest"]
                if manifest.get("showWhen", "always") == "no_results" and results:
                    continue
                ctx = {
                    "query": raw_q,
                    "options": manifest.get("options") or {},
                    "config": _plugin_config_section(
                        self.config, manifest["id"]
                    ),
                }
                try:
                    items = provider["search"](raw_q, ctx)
                except Exception as exc:  # noqa: BLE001 - isolate plugins
                    logger.warning(
                        "Plugin %s search failed: %s", manifest["id"], exc
                    )
                    continue
                if not isinstance(items, list):
                    continue
                for item in items:
                    normalized = _normalize_plugin_result(item, plugin, provider_id=str(provider.get("id", "")))
                    if normalized is not None:
                        results.append(normalized)
            return results

        def _launch_command(self, cmd: str) -> None:
            if not cmd:
                return
            # No shell: a crafted .desktop Exec can't inject commands.
            try:
                argv = shlex.split(cmd)
            except ValueError:
                argv = cmd.split()
            if argv:
                try:
                    subprocess.Popen(
                        argv,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        start_new_session=True,
                    )
                except OSError as exc:
                    logger.warning("Failed to launch %r: %s", argv[0], exc)

        def _find_provider(self, plugin_id: str, provider_id: str = ""):
            """Resolve a search provider by plugin/provider id (fallback: module)."""
            plugin = self.plugins.get(plugin_id)
            if plugin is None:
                return None, None
            provider = None
            for prov in self.rt.search_providers:
                if prov.get("manifest", {}).get("id") == plugin_id:
                    if not provider_id or str(prov.get("id")) == provider_id:
                        provider = prov
                        break
            if provider is None:
                for prov in self.rt.search_providers:
                    if prov.get("manifest", {}).get("id") == plugin_id:
                        provider = prov
                        break
            return plugin, provider

        @pyqtSlot(str)
        def launch(self, cmd: str):
            self._launch_command(cmd)
            self._visible = False
            self.visibilityChanged.emit(False)

        @pyqtSlot("QVariantMap", bool)
        def launchResult(self, result: dict, secondary: bool = False):
            if result.get("kind") == "plugin":
                plugin_id = str(result.get("plugin", ""))
                provider_id = str(result.get("provider", plugin_id))
                plugin, provider = self._find_provider(plugin_id, provider_id)
                if plugin is not None:
                    manifest = plugin["manifest"]
                    ctx = {
                        "secondary": secondary,
                        "options": manifest.get("options") or {},
                        "config": _plugin_config_section(
                            self.config, manifest["id"]
                        ),
                    }
                    payload = result.get("payload") or {}
                    activate_fn = (provider or {}).get("activate") or getattr(plugin.get("module"), "activate", None)
                    if callable(activate_fn):
                        def run(activate_fn=activate_fn, payload=payload, ctx=ctx, secondary=secondary, manifest=manifest):
                            try:
                                activate_fn(payload, ctx, secondary)
                            except Exception as exc:  # noqa: BLE001 - isolate plugins
                                logger.warning(
                                    "Plugin %s activate failed: %s",
                                    manifest["id"],
                                    exc,
                                )

                        threading.Thread(target=run, daemon=True).start()
            else:
                payload = result.get("payload") or {}
                self._launch_command(str(payload.get("exec", "")))
            self._visible = False
            self.visibilityChanged.emit(False)

        @pyqtSlot("QVariantMap", str, result="QString")
        def keybindingAction(self, result: dict, combo: str) -> str:
            """Action bound to `combo` by the result's plugin, or ""."""
            if result.get("kind") != "plugin":
                return ""
            plugin_id = str(result.get("plugin", ""))
            wanted = combo.lower().replace(" ", "")
            # Resolved contribution registry (includes manifest keybindings).
            for kb in self.rt.keybindings:
                if kb.get("plugin") != plugin_id:
                    continue
                if kb.get("scope", "results") != "results":
                    continue
                bound = str(kb.get("combo", "")).lower().replace(" ", "")
                if bound == wanted:
                    return str(kb.get("action", ""))
            # Fallback: manifest keybindings (legacy).
            plugin = self.plugins.get(plugin_id)
            if plugin is None:
                return ""
            bindings = plugin["manifest"].get("keybindings")
            if not isinstance(bindings, dict):
                return ""
            for action, bound in bindings.items():
                if isinstance(bound, str) and bound.lower().replace(" ", "") == wanted:
                    return str(action)
            return ""

        @pyqtSlot("QVariantMap", str, result="bool")
        def activateAction(self, result: dict, action: str) -> bool:
            """Run a plugin's optional handle_action hook (synchronous:
            QML refreshes results right after, so hooks must be fast).
            Returns True if handled — overlay stays open in that case.
            """
            if result.get("kind") != "plugin":
                return False
            plugin_id = str(result.get("plugin", ""))
            provider_id = str(result.get("provider", plugin_id))
            plugin, provider = self._find_provider(plugin_id, provider_id)
            if plugin is None:
                return False
            hook = (provider or {}).get("handle_action") or getattr(plugin.get("module"), "handle_action", None)
            manifest = plugin["manifest"]
            ctx = {
                "action": action,
                "options": manifest.get("options") or {},
                "config": _plugin_config_section(self.config, manifest["id"]),
            }
            payload = result.get("payload") or {}
            if callable(hook):
                try:
                    return bool(hook(action, payload, ctx))
                except Exception as exc:  # noqa: BLE001 - isolate plugins
                    logger.warning(
                        "Plugin %s handle_action(%s) failed: %s",
                        manifest["id"],
                        action,
                        exc,
                    )
                    return False
            # Fallback: registered action handler (api.register_action).
            action_entry = self.rt.actions.get(f"{plugin_id}:{action}") or self.rt.actions.get(action)
            if isinstance(action_entry, dict) and action_entry.get("plugin") == plugin_id:
                handler = action_entry.get("handler")
                if callable(handler):
                    try:
                        return bool(handler(action, payload, ctx))
                    except Exception as exc:  # noqa: BLE001 - isolate plugins
                        logger.warning(
                            "Plugin %s action(%s) failed: %s",
                            manifest["id"],
                            action,
                            exc,
                        )
                        return False
            return False

        def _normalize_preview(self, preview: object) -> dict:
            empty = {"visible": False, "title": "", "body": "", "lines": [], "kv": [], "image": "", "format": ""}
            if not isinstance(preview, dict):
                return empty
            title = str(preview.get("title", "") or "")
            body = str(preview.get("body", "") or "")
            image = str(preview.get("image", "") or "")
            fmt = str(preview.get("format", "") or "")
            lines = preview.get("lines") or []
            if not isinstance(lines, list):
                lines = []
            lines = [str(x) for x in lines if str(x).strip()]
            kv = preview.get("kv") or preview.get("fields") or []
            norm_kv = []
            if isinstance(kv, list):
                for item in kv:
                    if isinstance(item, dict):
                        k = str(item.get("k", item.get("key", "")) or "")
                        v = str(item.get("v", item.get("value", "")) or "")
                        if k or v:
                            norm_kv.append({"k": k, "v": v})
            visible = bool(title or body or lines or norm_kv or image)
            return {"visible": visible, "title": title, "body": body, "lines": lines, "kv": norm_kv, "image": image, "format": fmt}

        @pyqtSlot("QVariantMap", result="QVariantList")
        def actionsForResult(self, result: dict) -> list:
            """Return declarative actions available for a result."""
            actions = []
            if not isinstance(result, dict):
                return actions
            if result.get("kind") == "app":
                actions.append({"id": "launch", "label": "Launch", "combo": "Enter"})
                return actions
            plugin_id = str(result.get("plugin", ""))
            actions.append({"id": "activate", "label": "Run", "combo": "Enter"})
            actions.append({"id": "activate-secondary", "label": "Run (secondary)", "combo": "Alt+Enter"})
            seen = set()
            for kb in self.rt.keybindings:
                if kb.get("plugin") != plugin_id:
                    continue
                action = str(kb.get("action", ""))
                combo = str(kb.get("combo", ""))
                key = (action.lower(), combo.lower())
                if not action or key in seen:
                    continue
                seen.add(key)
                actions.append({"id": action, "label": action.replace("_", " ").title(), "combo": combo})
            return actions

        @pyqtSlot("QVariantMap", result="QVariantMap")
        def previewForResult(self, result: dict) -> dict:
            """Return a declarative preview payload for the selected result.

            Shape: {visible,title,body,lines,kv,image,format}
            Providers/plugins may supply preview via:
            - result.preview = {...}
            - provider/module preview(payload, ctx) -> dict
            """
            empty = {"visible": False, "title": "", "body": "", "lines": [], "kv": [], "image": "", "format": ""}
            if not isinstance(result, dict):
                return empty
            preview = result.get("preview")
            if isinstance(preview, dict):
                out = self._normalize_preview(preview)
                if out.get("visible"):
                    return out

            if result.get("kind") != "plugin":
                return empty

            plugin_id = str(result.get("plugin", ""))
            provider_id = str(result.get("provider", plugin_id))
            plugin, provider = self._find_provider(plugin_id, provider_id)
            if plugin is None:
                return empty
            hook = (provider or {}).get("preview") or getattr(plugin.get("module"), "preview", None)
            if not callable(hook):
                return empty
            manifest = plugin["manifest"]
            ctx = {
                "options": manifest.get("options") or {},
                "config": _plugin_config_section(self.config, manifest["id"]),
            }
            try:
                out = hook(result.get("payload") or {}, ctx)
            except Exception as exc:  # noqa: BLE001 - isolate plugins
                logger.warning(
                    "Plugin %s provider %s preview failed: %s",
                    manifest["id"],
                    provider_id,
                    exc,
                )
                return empty
            return self._normalize_preview(out)

    return ThemeIconProvider, Backend


def run_daemon():
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s"
    )
    try:
        from PyQt6.QtCore import QUrl
        from PyQt6.QtGui import QGuiApplication
        from PyQt6.QtQml import QQmlApplicationEngine
    except ImportError as exc:
        logger.error(
            "%s — install PyQt6 (Fedora/Nobara: sudo dnf install python3-pyqt6)",
            exc,
        )
        sys.exit(1)
    ThemeIconProvider, Backend = _load_daemon_classes()
    app = QGuiApplication(sys.argv)
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.addImageProvider("theme", ThemeIconProvider())
    context = engine.rootContext()
    if context is None:
        logger.error("QML engine has no root context")
        sys.exit(1)
    context.setContextProperty("backend", backend)
    qml_path = UI_DIR / "Main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_path)))
    if not engine.rootObjects():
        logger.error("Failed to load QML: %s", qml_path)
        sys.exit(1)
    sys.exit(app.exec())
