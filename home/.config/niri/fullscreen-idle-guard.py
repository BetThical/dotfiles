#!/usr/bin/env python3
"""Evita el bloqueo y apagado de pantalla mientras hay una ventana a pantalla completa.

niri no tiene un equivalente a las windowrules de Hyprland para inhibir el idle
por ventana, así que este guardián escucha el IPC de niri y lanza dos instancias
de swayidle:

- config-sleep: before-sleep / after-resume, siempre activa (seguridad al suspender).
- config: timeouts de bloqueo (gtklock) y DPMS; se detiene mientras la ventana
  enfocada ocupa toda la salida y se relanza al salir, de modo que los timers
  vuelven a empezar desde cero.

Una ventana se considera a pantalla completa cuando su tile_size coincide con
el tamaño lógico de la salida de su workspace (niri solo da ese tamaño completo
a ventanas fullscreen/maximizadas que tapan la barra).
"""

from __future__ import annotations

import fcntl
import json
import os
import select
import signal
import socket
import subprocess
import sys
import time
from pathlib import Path

SWAYIDLE_DIR = Path.home() / ".config" / "swayidle"
IDLE_CONFIG = SWAYIDLE_DIR / "config"
SLEEP_CONFIG = SWAYIDLE_DIR / "config-sleep"
META_REFRESH_INTERVAL = 10.0  # segundos entre refrescos de outputs/workspaces

_running = True


def log(msg: str) -> None:
    print(f"[fullscreen-idle-guard] {msg}", flush=True)


def find_niri_socket() -> str:
    path = os.environ.get("NIRI_SOCKET")
    if path and os.path.exists(path):
        return path

    runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    sockets = sorted(
        Path(runtime).glob("niri.*.sock"),
        key=lambda p: p.stat().st_mtime,
    )
    if sockets:
        return str(sockets[-1])

    raise RuntimeError(f"No se encontró el socket IPC de niri en {runtime}")


def niri_request(sock_path: str, payload: object):
    """Hace una petición puntual al IPC de niri y devuelve el valor de 'Ok'."""
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.settimeout(2.0)
        sock.connect(sock_path)
        sock.sendall((json.dumps(payload) + "\n").encode())

        data = bytearray()
        while not data.endswith(b"\n"):
            chunk = sock.recv(65536)
            if not chunk:
                break
            data += chunk

    response = json.loads(data)
    if "Ok" not in response:
        raise RuntimeError(f"niri respondió con error a {payload!r}: {response}")
    return response["Ok"]


class NiriState:
    def __init__(self) -> None:
        self.windows: dict[int, dict] = {}
        self.workspaces: dict[int, dict] = {}
        self.outputs: dict[str, dict] = {}
        self.focused_id: int | None = None

    def refresh_meta(self, sock_path: str) -> None:
        outputs = niri_request(sock_path, "Outputs")
        workspaces = niri_request(sock_path, "Workspaces")
        windows = niri_request(sock_path, "Windows")
        self.outputs = outputs.get("Outputs", {})
        self.workspaces = {
            ws["id"]: ws for ws in workspaces.get("Workspaces", [])
        }
        self.windows = {w["id"]: w for w in windows.get("Windows", [])}
        self.focused_id = next(
            (wid for wid, w in self.windows.items() if w.get("is_focused")),
            None,
        )

    def handle_event(self, event: dict) -> bool:
        """Actualiza el estado; devuelve True si cambió algo relevante."""
        changed = False

        if "WindowsChanged" in event:
            self.windows = {
                w["id"]: w for w in event["WindowsChanged"]["windows"]
            }
            self.focused_id = next(
                (wid for wid, w in self.windows.items() if w.get("is_focused")),
                None,
            )
            changed = True

        elif "WindowOpenedOrChanged" in event:
            window = event["WindowOpenedOrChanged"]["window"]
            self.windows[window["id"]] = window
            if window.get("is_focused"):
                self.focused_id = window["id"]
            changed = True

        elif "WindowClosed" in event:
            wid = event["WindowClosed"]["id"]
            self.windows.pop(wid, None)
            if self.focused_id == wid:
                self.focused_id = None
            changed = True

        elif "WindowFocusChanged" in event:
            self.focused_id = event["WindowFocusChanged"]["id"]
            changed = True

        elif "WindowLayoutsChanged" in event:
            for wid, layout in event["WindowLayoutsChanged"]["changes"]:
                if wid in self.windows:
                    self.windows[wid]["layout"] = layout
            changed = True

        elif "WorkspacesChanged" in event:
            self.workspaces = {
                ws["id"]: ws for ws in event["WorkspacesChanged"]["workspaces"]
            }
            changed = True

        elif "WorkspaceActivated" in event:
            changed = True

        return changed

    def focused_is_fullscreen(self) -> bool:
        window = self.windows.get(self.focused_id)
        if window is None or window.get("workspace_id") is None:
            return False

        layout = window.get("layout") or {}
        tile_size = layout.get("tile_size")
        if not tile_size:
            return False

        workspace = self.workspaces.get(window["workspace_id"])
        if not workspace:
            return False

        output = self.outputs.get(workspace.get("output"))
        if not output:
            return False

        logical = output.get("logical") or {}
        width, height = logical.get("width"), logical.get("height")
        if not width or not height:
            return False

        return (
            abs(tile_size[0] - width) <= 1.0
            and abs(tile_size[1] - height) <= 1.0
        )


class SwayidleManager:
    def __init__(self) -> None:
        self.sleep_proc: subprocess.Popen | None = None
        self.idle_proc: subprocess.Popen | None = None

    def ensure_sleep(self) -> None:
        if self.sleep_proc is None or self.sleep_proc.poll() is not None:
            self.sleep_proc = subprocess.Popen(
                ["swayidle", "-w", "-C", str(SLEEP_CONFIG)]
            )
            log("swayidle de suspensión activo")

    def set_idle_enabled(self, enabled: bool) -> None:
        if enabled:
            if self.idle_proc is None or self.idle_proc.poll() is not None:
                self.idle_proc = subprocess.Popen(
                    ["swayidle", "-w", "-C", str(IDLE_CONFIG)]
                )
                log("timers de bloqueo/DPMS activos")
        else:
            proc = self.idle_proc
            self.idle_proc = None
            if proc is not None and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
                log("timers de bloqueo/DPMS pausados (pantalla completa)")

    def close(self) -> None:
        for proc in (self.idle_proc, self.sleep_proc):
            if proc is not None and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()


def handle_stop_signal(signum, _frame) -> None:
    global _running
    _running = False


def main() -> int:
    signal.signal(signal.SIGTERM, handle_stop_signal)
    signal.signal(signal.SIGINT, handle_stop_signal)
    signal.signal(signal.SIGHUP, handle_stop_signal)

    runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    lock_path = Path(runtime) / "niri-fullscreen-idle-guard.lock"
    lock_file = open(lock_path, "w")
    try:
        fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        log("ya hay otra instancia en ejecución; saliendo")
        return 0
    lock_file.write(f"{os.getpid()}\n")
    lock_file.flush()

    if not IDLE_CONFIG.is_file() or not SLEEP_CONFIG.is_file():
        log(
            "faltan configs de swayidle "
            f"({IDLE_CONFIG} y/o {SLEEP_CONFIG}); saliendo"
        )
        return 1

    sock_path = find_niri_socket()
    state = NiriState()
    try:
        state.refresh_meta(sock_path)
    except Exception as exc:  # noqa: BLE001
        log(f"no se pudo leer el estado inicial de niri: {exc}")
        return 1

    manager = SwayidleManager()
    manager.ensure_sleep()
    last_fullscreen: bool | None = None

    def apply_state(force: bool = False) -> None:
        nonlocal last_fullscreen
        fullscreen = state.focused_is_fullscreen()
        if force or fullscreen != last_fullscreen:
            if fullscreen != last_fullscreen:
                log(
                    "ventana a pantalla completa enfocada"
                    if fullscreen
                    else "sin ventana a pantalla completa enfocada"
                )
            last_fullscreen = fullscreen
        manager.set_idle_enabled(not fullscreen)

    apply_state(force=True)

    # Stream de eventos del compositor.
    stream = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    stream.connect(sock_path)
    stream.sendall(b'"EventStream"\n')
    stream.setblocking(False)
    buffer = b""
    next_meta_refresh = time.monotonic() + META_REFRESH_INTERVAL

    try:
        while _running:
            timeout = min(0.5, max(0.0, next_meta_refresh - time.monotonic()))
            readable, _, _ = select.select([stream], [], [], timeout)

            if readable:
                try:
                    chunk = stream.recv(65536)
                except BlockingIOError:
                    chunk = b""
                except ConnectionError:
                    chunk = b""
                if chunk == b"" and readable:
                    log("el stream de eventos de niri se cerró; saliendo")
                    break
                buffer += chunk

                while b"\n" in buffer:
                    raw_line, buffer = buffer.split(b"\n", 1)
                    if not raw_line.strip():
                        continue
                    try:
                        event = json.loads(raw_line)
                    except json.JSONDecodeError:
                        continue
                    if isinstance(event, dict) and state.handle_event(event):
                        apply_state()

            now = time.monotonic()
            if now >= next_meta_refresh:
                try:
                    state.refresh_meta(sock_path)
                    apply_state()
                except Exception as exc:  # noqa: BLE001
                    log(f"no se pudo refrescar outputs/workspaces: {exc}")
                next_meta_refresh = now + META_REFRESH_INTERVAL

            # Supervisa los procesos hijos y corrige el estado si hace falta.
            manager.ensure_sleep()
            if last_fullscreen is not None:
                manager.set_idle_enabled(not last_fullscreen)
    finally:
        manager.close()
        stream.close()
        lock_file.close()

    return 0


if __name__ == "__main__":
    sys.exit(main())
