"""UNIX-socket IPC client (the server side lives in ``daemon.py``)."""

import json
import socket

from .paths import SOCK_PATH


def send_ipc(payload: dict) -> dict:
    if not SOCK_PATH.exists():
        return {"ok": False, "error": "daemon not running"}
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(1.5)
            s.connect(str(SOCK_PATH))
            s.sendall((json.dumps(payload) + "\n").encode("utf-8"))
            data = b""
            while not data.endswith(b"\n"):
                chunk = s.recv(4096)
                if not chunk:
                    break
                data += chunk
        return json.loads(data.decode("utf-8") or "{}")
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        # Stale socket from a crashed daemon, timeout, malformed reply, ...
        return {"ok": False, "error": str(exc)}
