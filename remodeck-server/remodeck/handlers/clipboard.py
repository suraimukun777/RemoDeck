import pyperclip


class ClipboardHandler:
    def __init__(self):
        self._last_clipboard: str = ""
        try:
            self._last_clipboard = pyperclip.paste()
        except Exception:
            pass

    def handle(self, message: dict) -> None:
        text = message.get("text", "")
        pyperclip.copy(text)
        self._last_clipboard = text

    def poll_clipboard(self) -> tuple[bool, str]:
        try:
            current = pyperclip.paste()
        except Exception:
            return False, self._last_clipboard
        changed = current != self._last_clipboard
        if changed:
            self._last_clipboard = current
        return changed, current
