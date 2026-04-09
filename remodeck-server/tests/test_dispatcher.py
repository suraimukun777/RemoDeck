import json
import pytest
from remodeck.dispatcher import Dispatcher


class FakeHandler:
    def __init__(self):
        self.calls = []

    def handle(self, message: dict):
        self.calls.append(message)


def test_dispatch_mouse_move():
    mouse = FakeHandler()
    d = Dispatcher(mouse=mouse)
    msg = {"type": "mouse_move", "dx": 10, "dy": 5}
    d.dispatch(json.dumps(msg))
    assert mouse.calls == [msg]


def test_dispatch_mouse_click():
    mouse = FakeHandler()
    d = Dispatcher(mouse=mouse)
    msg = {"type": "mouse_click", "button": "left"}
    d.dispatch(json.dumps(msg))
    assert mouse.calls == [msg]


def test_dispatch_key_press():
    keyboard = FakeHandler()
    d = Dispatcher(keyboard=keyboard)
    msg = {"type": "key_press", "key": "a"}
    d.dispatch(json.dumps(msg))
    assert keyboard.calls == [msg]


def test_dispatch_media():
    media = FakeHandler()
    d = Dispatcher(media=media)
    msg = {"type": "media", "action": "play_pause"}
    d.dispatch(json.dumps(msg))
    assert media.calls == [msg]


def test_dispatch_clipboard():
    clipboard = FakeHandler()
    d = Dispatcher(clipboard=clipboard)
    msg = {"type": "clipboard_sync", "text": "hello"}
    d.dispatch(json.dumps(msg))
    assert clipboard.calls == [msg]


def test_dispatch_unknown_type_raises():
    d = Dispatcher()
    with pytest.raises(ValueError, match="Unknown message type"):
        d.dispatch(json.dumps({"type": "unknown"}))


def test_dispatch_invalid_json_raises():
    d = Dispatcher()
    with pytest.raises(json.JSONDecodeError):
        d.dispatch("not json")
