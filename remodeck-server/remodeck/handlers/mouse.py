import ctypes
import logging
import platform

from pynput.mouse import Controller as PynputMouse, Button
from remodeck.config import Config

log = logging.getLogger(__name__)

BUTTON_MAP = {
    "left": Button.left,
    "right": Button.right,
    "middle": Button.middle,
}

_IS_MACOS = platform.system() == "Darwin"

if _IS_MACOS:
    import Quartz


def _check_accessibility() -> bool:
    if not _IS_MACOS:
        return True
    try:
        lib = ctypes.cdll.LoadLibrary(
            "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        )
        return bool(lib.AXIsProcessTrusted())
    except Exception:
        return True


def _quartz_move(dx: int, dy: int) -> None:
    """Move cursor (no button held)."""
    pos = Quartz.CGEventGetLocation(Quartz.CGEventCreate(None))
    Quartz.CGWarpMouseCursorPosition((pos.x + dx, pos.y + dy))


def _quartz_drag(dx: int, dy: int) -> None:
    """Move cursor while left button is held (generates drag events)."""
    pos = Quartz.CGEventGetLocation(Quartz.CGEventCreate(None))
    new_pos = (pos.x + dx, pos.y + dy)
    event = Quartz.CGEventCreateMouseEvent(
        None, Quartz.kCGEventLeftMouseDragged, new_pos, 0
    )
    Quartz.CGEventPost(Quartz.kCGHIDEventTap, event)


def _quartz_scroll(dx: int, dy: int) -> None:
    Quartz.CGEventPost(
        Quartz.kCGHIDEventTap,
        Quartz.CGEventCreateScrollWheelEvent(
            None, Quartz.kCGScrollEventUnitPixel, 2, dy, dx,
        ),
    )


class MouseHandler:
    def __init__(self, config: Config):
        self._mouse = PynputMouse()
        self._left_held = False
        has_access = _check_accessibility()
        if not has_access:
            log.warning(
                "Mouse control will NOT work! "
                "Add this app to System Settings > Privacy & Security > Accessibility"
            )

    def handle(self, message: dict) -> None:
        msg_type = message["type"]

        if msg_type == "mouse_move":
            dx = int(message["dx"])
            dy = int(message["dy"])
            if _IS_MACOS:
                if self._left_held:
                    _quartz_drag(dx, dy)
                else:
                    _quartz_move(dx, dy)
            else:
                self._mouse.move(dx, dy)
        elif msg_type == "mouse_click":
            button = BUTTON_MAP[message["button"]]
            self._mouse.click(button, 1)
        elif msg_type == "mouse_double_click":
            button = BUTTON_MAP[message["button"]]
            self._mouse.click(button, 2)
        elif msg_type == "scroll":
            dx = int(message["dx"])
            dy = int(message["dy"])
            if _IS_MACOS:
                _quartz_scroll(dx, dy)
            else:
                self._mouse.scroll(dx, dy)
        elif msg_type == "mouse_down":
            button = BUTTON_MAP[message["button"]]
            if message["button"] == "left":
                self._left_held = True
            self._mouse.press(button)
        elif msg_type == "mouse_up":
            button = BUTTON_MAP[message["button"]]
            if message["button"] == "left":
                self._left_held = False
            self._mouse.release(button)
