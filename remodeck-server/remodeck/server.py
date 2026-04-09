import asyncio
import json
import platform
import socket
import logging
from typing import Callable
from websockets.asyncio.server import serve

from remodeck.config import Config
from remodeck.auth import PinAuth
from remodeck.dispatcher import Dispatcher
from remodeck.handlers.mouse import MouseHandler
from remodeck.handlers.keyboard import KeyboardHandler
from remodeck.handlers.media import MediaHandler
from remodeck.handlers.clipboard import ClipboardHandler

logger = logging.getLogger(__name__)


class RemoDeckServer:
    def __init__(
        self,
        config: Config,
        on_status_change: Callable[[str, dict], None] | None = None,
    ):
        self._config = config
        self._on_status_change = on_status_change
        self._auth = PinAuth()
        self._auth.generate_pin()
        self._clipboard = ClipboardHandler()
        self._dispatcher = Dispatcher(
            mouse=MouseHandler(config),
            keyboard=KeyboardHandler(),
            media=MediaHandler(),
            clipboard=self._clipboard,
        )
        self._server = None
        self._running = False
        self._authenticated_clients: set = set()
        self._loop: asyncio.AbstractEventLoop | None = None

    def _notify(self, event: str, data: dict) -> None:
        if self._on_status_change is not None:
            try:
                self._on_status_change(event, data)
            except Exception as e:
                logger.error(f"Status callback error: {e}")

    def get_current_pin(self) -> str | None:
        return self._auth.current_pin

    def regenerate_pin(self) -> str:
        self._auth.generate_pin()
        new_pin = self._auth.current_pin
        self._notify("pin_changed", {"pin": new_pin})
        return new_pin

    async def start(self):
        self._loop = asyncio.get_running_loop()
        self._running = True
        self._server = await serve(
            self._handle_client,
            self._config.host,
            self._config.port,
        )
        clipboard_task = asyncio.create_task(self._clipboard_poll_loop())
        try:
            await asyncio.Future()
        except asyncio.CancelledError:
            pass
        finally:
            self._running = False
            clipboard_task.cancel()
            self._server.close()

    def stop(self):
        self._running = False
        if self._server:
            self._server.close()

    def disconnect_all(self) -> None:
        if self._loop is None or not self._loop.is_running():
            return
        asyncio.run_coroutine_threadsafe(self._disconnect_all_async(), self._loop)

    async def _disconnect_all_async(self) -> None:
        clients = list(self._authenticated_clients)
        for ws in clients:
            try:
                await ws.close()
            except Exception as e:
                logger.error(f"Error closing client: {e}")

    async def _handle_client(self, websocket):
        await websocket.send(json.dumps({"type": "auth_required"}))
        was_authenticated = False
        try:
            auth_msg = await asyncio.wait_for(websocket.recv(), timeout=30)
            data = json.loads(auth_msg)
            if data.get("type") != "auth" or not self._auth.verify(
                data.get("pin", "")
            ):
                await websocket.send(
                    json.dumps(
                        {
                            "type": "error",
                            "message": "Authentication failed: invalid PIN",
                        }
                    )
                )
                return
            self._auth.generate_pin()
            hostname = socket.gethostname()
            os_name = platform.system().lower()
            if os_name == "darwin":
                os_name = "macos"
            await websocket.send(
                json.dumps(
                    {
                        "type": "connected",
                        "hostname": hostname,
                        "os": os_name,
                    }
                )
            )
            self._authenticated_clients.add(websocket)
            was_authenticated = True
            self._notify("client_connected", {"hostname": hostname})
            await self._message_loop(websocket)
        except asyncio.TimeoutError:
            await websocket.send(
                json.dumps(
                    {
                        "type": "error",
                        "message": "Authentication timeout",
                    }
                )
            )
        except Exception as e:
            logger.error(f"Client error: {e}")
        finally:
            self._authenticated_clients.discard(websocket)
            if was_authenticated:
                self._notify("client_disconnected", {})

    async def _message_loop(self, websocket):
        async for raw in websocket:
            try:
                data = json.loads(raw)
                if data.get("type") == "ping":
                    await websocket.send(json.dumps({"type": "pong"}))
                else:
                    self._dispatcher.dispatch(raw)
            except Exception as e:
                logger.error(f"Message handling error: {e}")
                await websocket.send(
                    json.dumps(
                        {
                            "type": "error",
                            "message": str(e),
                        }
                    )
                )

    async def _clipboard_poll_loop(self):
        while self._running:
            await asyncio.sleep(self._config.clipboard_poll_interval)
            changed, text = self._clipboard.poll_clipboard()
            if changed and self._authenticated_clients:
                msg = json.dumps({"type": "clipboard_sync", "text": text})
                for ws in list(self._authenticated_clients):
                    try:
                        await ws.send(msg)
                    except Exception:
                        self._authenticated_clients.discard(ws)
