import platform
import subprocess

from pynput.keyboard import Controller as PynputKeyboard, Key

SPECIAL_KEYS = {
    "enter": Key.enter, "tab": Key.tab, "esc": Key.esc, "escape": Key.esc,
    "backspace": Key.backspace, "delete": Key.delete, "space": Key.space,
    "up": Key.up, "down": Key.down, "left": Key.left, "right": Key.right,
    "home": Key.home, "end": Key.end, "page_up": Key.page_up, "page_down": Key.page_down,
    "ctrl": Key.ctrl_l, "alt": Key.alt_l, "shift": Key.shift_l,
    "cmd": Key.cmd, "super": Key.cmd,
    "f1": Key.f1, "f2": Key.f2, "f3": Key.f3, "f4": Key.f4,
    "f5": Key.f5, "f6": Key.f6, "f7": Key.f7, "f8": Key.f8,
    "f9": Key.f9, "f10": Key.f10, "f11": Key.f11, "f12": Key.f12,
}

_IS_MACOS = platform.system() == "Darwin"


def _resolve_key(key_name: str):
    if key_name in SPECIAL_KEYS:
        return SPECIAL_KEYS[key_name]
    if len(key_name) == 1:
        return key_name
    raise ValueError(f"Unknown key: {key_name}")


class KeyboardHandler:
    def __init__(self):
        self._keyboard = PynputKeyboard()

    def handle(self, message: dict) -> None:
        msg_type = message["type"]
        if msg_type == "key_press":
            key = _resolve_key(message["key"])
            self._keyboard.press(key)
            self._keyboard.release(key)
        elif msg_type == "key_combo":
            keys = message["keys"]
            # macOS system shortcuts (space switching) via AppleScript
            if _IS_MACOS and len(keys) == 2 and keys[0] == "ctrl" and keys[1] in ("left", "right", "up", "down"):
                self._applescript_key(keys[1], "control down")
            else:
                resolved = [_resolve_key(k) for k in keys]
                for k in resolved:
                    self._keyboard.press(k)
                for k in reversed(resolved):
                    self._keyboard.release(k)
        elif msg_type == "text_input":
            text = message["text"]
            if _IS_MACOS:
                self._type_via_clipboard(text)
            else:
                self._keyboard.type(text)

    # macOS arrow key codes for AppleScript
    _KEY_CODES = {"left": 123, "right": 124, "down": 125, "up": 126}

    def _applescript_key(self, arrow: str, modifiers: str) -> None:
        """Trigger system shortcuts via AppleScript (works for Mission Control etc.)."""
        code = self._KEY_CODES.get(arrow)
        if code is None:
            return
        script = f'tell application "System Events" to key code {code} using {modifiers}'
        subprocess.Popen(["osascript", "-e", script],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def _type_via_clipboard(self, text: str) -> None:
        """Type text via clipboard paste (reliable regardless of IME state)."""
        # Save current clipboard
        try:
            old_clip = subprocess.run(
                ["pbpaste"], capture_output=True, text=True, timeout=2
            ).stdout
        except Exception:
            old_clip = None

        # Set clipboard to our text
        subprocess.run(
            ["pbcopy"], input=text, text=True, timeout=2
        )

        # Paste (Cmd+V)
        self._keyboard.press(Key.cmd)
        self._keyboard.press("v")
        self._keyboard.release("v")
        self._keyboard.release(Key.cmd)

        # Restore old clipboard after a short delay
        if old_clip is not None:
            import threading
            def restore():
                import time
                time.sleep(0.3)
                try:
                    subprocess.run(
                        ["pbcopy"], input=old_clip, text=True, timeout=2
                    )
                except Exception:
                    pass
            threading.Thread(target=restore, daemon=True).start()
