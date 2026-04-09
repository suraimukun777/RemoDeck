import json
import logging
from typing import Protocol

logger = logging.getLogger(__name__)


class Handler(Protocol):
    def handle(self, message: dict) -> None: ...


MOUSE_TYPES = {"mouse_move", "mouse_click", "mouse_double_click", "scroll", "mouse_down", "mouse_up"}
KEYBOARD_TYPES = {"key_press", "key_combo", "text_input"}
MEDIA_TYPES = {"media"}
CLIPBOARD_TYPES = {"clipboard_sync"}


class Dispatcher:
    def __init__(
        self,
        mouse: Handler | None = None,
        keyboard: Handler | None = None,
        media: Handler | None = None,
        clipboard: Handler | None = None,
    ):
        self._mouse = mouse
        self._keyboard = keyboard
        self._media = media
        self._clipboard = clipboard

    def dispatch(self, raw: str) -> None:
        message = json.loads(raw)
        msg_type = message.get("type", "")

        if msg_type in MOUSE_TYPES:
            if self._mouse:
                self._mouse.handle(message)
            else:
                logger.warning(f"No mouse handler registered for {msg_type}")
        elif msg_type in KEYBOARD_TYPES:
            if self._keyboard:
                self._keyboard.handle(message)
            else:
                logger.warning(f"No keyboard handler registered for {msg_type}")
        elif msg_type in MEDIA_TYPES:
            if self._media:
                self._media.handle(message)
            else:
                logger.warning(f"No media handler registered for {msg_type}")
        elif msg_type in CLIPBOARD_TYPES:
            if self._clipboard:
                self._clipboard.handle(message)
            else:
                logger.warning(f"No clipboard handler registered for {msg_type}")
        else:
            raise ValueError(f"Unknown message type: {msg_type}")
