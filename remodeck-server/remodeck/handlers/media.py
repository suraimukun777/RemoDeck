from pynput.keyboard import Controller as PynputKeyboard, Key

MEDIA_KEY_MAP = {
    "play_pause": Key.media_play_pause,
    "next": Key.media_next,
    "prev": Key.media_previous,
    "vol_up": Key.media_volume_up,
    "vol_down": Key.media_volume_down,
    "mute": Key.media_volume_mute,
}


class MediaHandler:
    def __init__(self):
        self._keyboard = PynputKeyboard()

    def handle(self, message: dict) -> None:
        action = message.get("action", "")
        key = MEDIA_KEY_MAP.get(action)
        if key is None:
            return
        self._keyboard.press(key)
        self._keyboard.release(key)
