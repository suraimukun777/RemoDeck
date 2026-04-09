# RemoDeck Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a cross-platform remote control app (RemoDeck) that lets a smartphone control a PC's mouse, keyboard, media, and clipboard over WebSocket.

**Architecture:** Two components — a Python WebSocket server running on the PC (using pynput for input control, pyperclip for clipboard, websockets for communication) and a Flutter mobile app (iOS/Android) that sends JSON commands. Server-first development: build and test the PC server with wscat/pytest, then build the Flutter app.

**Tech Stack:** Python 3.11+ (pynput, websockets, pyperclip, qrcode), Flutter/Dart (web_socket_channel, mobile_scanner, shared_preferences, google_mobile_ads)

---

## File Structure

### PC Server (`remodeck-server/`)

```
remodeck-server/
├── remodeck/
│   ├── __init__.py
│   ├── config.py          # ポート、感度等の設定
│   ├── discovery.py       # ローカルIP取得・QRコード生成
│   ├── auth.py            # PIN生成・検証
│   ├── server.py          # WebSocketサーバー本体
│   ├── dispatcher.py      # メッセージをhandlerへ振り分け
│   └── handlers/
│       ├── __init__.py
│       ├── mouse.py       # マウス制御
│       ├── keyboard.py    # キーボード制御
│       ├── media.py       # メディアキー制御
│       └── clipboard.py   # クリップボード同期
├── tests/
│   ├── test_config.py
│   ├── test_discovery.py
│   ├── test_auth.py
│   ├── test_dispatcher.py
│   ├── test_mouse.py
│   ├── test_keyboard.py
│   ├── test_media.py
│   ├── test_clipboard.py
│   └── test_server_integration.py
├── main.py                # エントリポイント
├── requirements.txt
└── pyproject.toml
```

### Flutter App (`remodeck-app/`)

```
remodeck-app/
├── lib/
│   ├── main.dart
│   ├── app.dart
│   ├── models/
│   │   └── message.dart
│   ├── services/
│   │   ├── websocket_service.dart
│   │   ├── connection_store.dart
│   │   ├── settings_store.dart
│   │   ├── clipboard_service.dart
│   │   └── pro_service.dart
│   ├── screens/
│   │   ├── connect_screen.dart
│   │   ├── home_screen.dart
│   │   └── settings_screen.dart
│   └── widgets/
│       ├── trackpad.dart
│       ├── keyboard_panel.dart
│       ├── media_panel.dart
│       ├── shortcut_grid.dart
│       ├── clipboard_panel.dart
│       └── connection_indicator.dart
├── test/
│   ├── models/
│   │   └── message_test.dart
│   ├── services/
│   │   └── websocket_service_test.dart
│   └── widgets/
│       ├── trackpad_test.dart
│       ├── keyboard_panel_test.dart
│       └── media_panel_test.dart
└── pubspec.yaml
```

---

## Phase 1: PC Server — Core Infrastructure (Tasks 1-4)

### Task 1: Project Setup + Config

**Files:**
- Create: `remodeck-server/pyproject.toml`
- Create: `remodeck-server/requirements.txt`
- Create: `remodeck-server/remodeck/__init__.py`
- Create: `remodeck-server/remodeck/config.py`
- Create: `remodeck-server/tests/test_config.py`

- [ ] **Step 1: Create project structure and dependencies**

```bash
cd /Users/kugeraihikaru/アプリ/app5
mkdir -p remodeck-server/remodeck/handlers remodeck-server/tests
```

Write `remodeck-server/requirements.txt`:
```
pynput>=1.7.6
websockets>=12.0
pyperclip>=1.8.2
qrcode>=7.4
```

Write `remodeck-server/pyproject.toml`:
```toml
[project]
name = "remodeck-server"
version = "0.1.0"
requires-python = ">=3.11"

[tool.pytest.ini_options]
testpaths = ["tests"]
```

Write `remodeck-server/remodeck/__init__.py`:
```python
"""RemoDeck - Remote control server."""
```

- [ ] **Step 2: Write failing test for config**

Write `remodeck-server/tests/test_config.py`:
```python
from remodeck.config import Config


def test_default_config():
    config = Config()
    assert config.port == 8765
    assert config.host == "0.0.0.0"
    assert config.heartbeat_interval == 5
    assert config.heartbeat_timeout == 3
    assert config.mouse_sensitivity == 1.0
    assert config.mouse_acceleration is True
    assert config.clipboard_poll_interval == 1.0


def test_custom_config():
    config = Config(port=9000, mouse_sensitivity=2.0)
    assert config.port == 9000
    assert config.mouse_sensitivity == 2.0
    assert config.host == "0.0.0.0"  # default preserved
```

- [ ] **Step 3: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_config.py -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'remodeck.config'`

- [ ] **Step 4: Implement config**

Write `remodeck-server/remodeck/config.py`:
```python
from dataclasses import dataclass


@dataclass
class Config:
    host: str = "0.0.0.0"
    port: int = 8765
    heartbeat_interval: int = 5
    heartbeat_timeout: int = 3
    mouse_sensitivity: float = 1.0
    mouse_acceleration: bool = True
    clipboard_poll_interval: float = 1.0
```

- [ ] **Step 5: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_config.py -v`
Expected: 2 passed

- [ ] **Step 6: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/
git commit -m "feat(server): add project setup and config module"
```

---

### Task 2: Discovery (IP + QR Code)

**Files:**
- Create: `remodeck-server/remodeck/discovery.py`
- Create: `remodeck-server/tests/test_discovery.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_discovery.py`:
```python
import re
from unittest.mock import patch
from remodeck.discovery import get_local_ip, generate_qr_text, build_ws_url


def test_get_local_ip_returns_ip_format():
    ip = get_local_ip()
    assert re.match(r"\d+\.\d+\.\d+\.\d+", ip)


def test_get_local_ip_not_loopback():
    ip = get_local_ip()
    # May be 127.0.0.1 if no network; that's ok for test
    assert isinstance(ip, str)


def test_build_ws_url():
    url = build_ws_url("192.168.1.10", 8765)
    assert url == "ws://192.168.1.10:8765"


def test_build_ws_url_custom_port():
    url = build_ws_url("10.0.0.5", 9000)
    assert url == "ws://10.0.0.5:9000"


def test_generate_qr_text():
    qr = generate_qr_text("ws://192.168.1.10:8765")
    assert isinstance(qr, str)
    assert len(qr) > 0  # QR as ASCII art
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_discovery.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Install dependencies and implement**

```bash
cd /Users/kugeraihikaru/アプリ/app5/remodeck-server
pip install qrcode
```

Write `remodeck-server/remodeck/discovery.py`:
```python
import socket
import io
import qrcode


def get_local_ip() -> str:
    """Get the local IP address by connecting to an external address."""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except OSError:
        return "127.0.0.1"


def build_ws_url(ip: str, port: int) -> str:
    return f"ws://{ip}:{port}"


def generate_qr_text(url: str) -> str:
    """Generate QR code as ASCII text for terminal display."""
    qr = qrcode.QRCode(
        version=1,
        error_correction=qrcode.constants.ERROR_CORRECT_L,
        box_size=1,
        border=1,
    )
    qr.add_data(url)
    qr.make(fit=True)
    f = io.StringIO()
    qr.print_ascii(out=f)
    return f.getvalue()
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_discovery.py -v`
Expected: 5 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/discovery.py remodeck-server/tests/test_discovery.py
git commit -m "feat(server): add discovery module (IP detection + QR code)"
```

---

### Task 3: Auth (PIN Generation + Verification)

**Files:**
- Create: `remodeck-server/remodeck/auth.py`
- Create: `remodeck-server/tests/test_auth.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_auth.py`:
```python
from remodeck.auth import PinAuth


def test_generate_pin_is_4_digits():
    auth = PinAuth()
    pin = auth.generate_pin()
    assert len(pin) == 4
    assert pin.isdigit()


def test_generate_pin_is_random():
    auth = PinAuth()
    pins = {auth.generate_pin() for _ in range(20)}
    assert len(pins) > 1  # not always the same


def test_verify_correct_pin():
    auth = PinAuth()
    pin = auth.generate_pin()
    assert auth.verify(pin) is True


def test_verify_wrong_pin():
    auth = PinAuth()
    auth.generate_pin()
    assert auth.verify("0000") is False or auth.current_pin == "0000"


def test_verify_clears_pin_on_success():
    auth = PinAuth()
    pin = auth.generate_pin()
    auth.verify(pin)
    assert auth.current_pin is None


def test_verify_none_when_no_pin():
    auth = PinAuth()
    assert auth.verify("1234") is False
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_auth.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Implement auth**

Write `remodeck-server/remodeck/auth.py`:
```python
import random


class PinAuth:
    def __init__(self):
        self.current_pin: str | None = None

    def generate_pin(self) -> str:
        self.current_pin = f"{random.randint(0, 9999):04d}"
        return self.current_pin

    def verify(self, pin: str) -> bool:
        if self.current_pin is None:
            return False
        if pin == self.current_pin:
            self.current_pin = None
            return True
        return False
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_auth.py -v`
Expected: 6 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/auth.py remodeck-server/tests/test_auth.py
git commit -m "feat(server): add PIN authentication module"
```

---

### Task 4: Message Dispatcher

**Files:**
- Create: `remodeck-server/remodeck/dispatcher.py`
- Create: `remodeck-server/tests/test_dispatcher.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_dispatcher.py`:
```python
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_dispatcher.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Implement dispatcher**

Write `remodeck-server/remodeck/dispatcher.py`:
```python
import json
from typing import Protocol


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
        elif msg_type in KEYBOARD_TYPES:
            if self._keyboard:
                self._keyboard.handle(message)
        elif msg_type in MEDIA_TYPES:
            if self._media:
                self._media.handle(message)
        elif msg_type in CLIPBOARD_TYPES:
            if self._clipboard:
                self._clipboard.handle(message)
        else:
            raise ValueError(f"Unknown message type: {msg_type}")
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_dispatcher.py -v`
Expected: 7 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/dispatcher.py remodeck-server/tests/test_dispatcher.py
git commit -m "feat(server): add message dispatcher with type routing"
```

---

## Phase 2: PC Server — Handlers (Tasks 5-8)

### Task 5: Mouse Handler

**Files:**
- Create: `remodeck-server/remodeck/handlers/__init__.py`
- Create: `remodeck-server/remodeck/handlers/mouse.py`
- Create: `remodeck-server/tests/test_mouse.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/remodeck/handlers/__init__.py`:
```python
```

Write `remodeck-server/tests/test_mouse.py`:
```python
from unittest.mock import MagicMock, patch, call
from remodeck.handlers.mouse import MouseHandler
from remodeck.config import Config


@patch("remodeck.handlers.mouse.PynputMouse")
def test_mouse_move(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config())
    handler.handle({"type": "mouse_move", "dx": 10.0, "dy": 5.0})
    mock_mouse.move.assert_called_once_with(10.0, 5.0)


@patch("remodeck.handlers.mouse.PynputMouse")
def test_mouse_move_with_sensitivity(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config(mouse_sensitivity=2.0))
    handler.handle({"type": "mouse_move", "dx": 10.0, "dy": 5.0})
    mock_mouse.move.assert_called_once_with(20.0, 10.0)


@patch("remodeck.handlers.mouse.PynputMouse")
def test_mouse_click_left(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config())
    handler.handle({"type": "mouse_click", "button": "left"})
    mock_mouse.click.assert_called_once()


@patch("remodeck.handlers.mouse.PynputMouse")
def test_mouse_double_click(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config())
    handler.handle({"type": "mouse_double_click", "button": "left"})
    mock_mouse.click.assert_called_once_with(mock_mouse.click.call_args[0][0], 2)


@patch("remodeck.handlers.mouse.PynputMouse")
def test_scroll(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config())
    handler.handle({"type": "scroll", "dx": 0, "dy": -3})
    mock_mouse.scroll.assert_called_once_with(0, -3)


@patch("remodeck.handlers.mouse.PynputMouse")
def test_mouse_down(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config())
    handler.handle({"type": "mouse_down", "button": "left"})
    mock_mouse.press.assert_called_once()


@patch("remodeck.handlers.mouse.PynputMouse")
def test_mouse_up(mock_mouse_cls):
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config())
    handler.handle({"type": "mouse_up", "button": "left"})
    mock_mouse.release.assert_called_once()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && pip install pynput && python -m pytest tests/test_mouse.py -v`
Expected: FAIL with `ModuleNotFoundError: No module named 'remodeck.handlers.mouse'`

- [ ] **Step 3: Implement mouse handler**

Write `remodeck-server/remodeck/handlers/mouse.py`:
```python
from pynput.mouse import Controller as PynputMouse, Button
from remodeck.config import Config

BUTTON_MAP = {
    "left": Button.left,
    "right": Button.right,
    "middle": Button.middle,
}


class MouseHandler:
    def __init__(self, config: Config):
        self._mouse = PynputMouse()
        self._sensitivity = config.mouse_sensitivity

    def handle(self, message: dict) -> None:
        msg_type = message["type"]

        if msg_type == "mouse_move":
            dx = message["dx"] * self._sensitivity
            dy = message["dy"] * self._sensitivity
            self._mouse.move(dx, dy)

        elif msg_type == "mouse_click":
            button = BUTTON_MAP[message["button"]]
            self._mouse.click(button, 1)

        elif msg_type == "mouse_double_click":
            button = BUTTON_MAP[message["button"]]
            self._mouse.click(button, 2)

        elif msg_type == "scroll":
            self._mouse.scroll(message["dx"], message["dy"])

        elif msg_type == "mouse_down":
            button = BUTTON_MAP[message["button"]]
            self._mouse.press(button)

        elif msg_type == "mouse_up":
            button = BUTTON_MAP[message["button"]]
            self._mouse.release(button)
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_mouse.py -v`
Expected: 7 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/handlers/ remodeck-server/tests/test_mouse.py
git commit -m "feat(server): add mouse handler with sensitivity support"
```

---

### Task 6: Keyboard Handler

**Files:**
- Create: `remodeck-server/remodeck/handlers/keyboard.py`
- Create: `remodeck-server/tests/test_keyboard.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_keyboard.py`:
```python
from unittest.mock import MagicMock, patch, call
from remodeck.handlers.keyboard import KeyboardHandler


@patch("remodeck.handlers.keyboard.PynputKeyboard")
def test_key_press_letter(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = KeyboardHandler()
    handler.handle({"type": "key_press", "key": "a"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.keyboard.PynputKeyboard")
def test_key_press_special(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = KeyboardHandler()
    handler.handle({"type": "key_press", "key": "enter"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.keyboard.PynputKeyboard")
def test_key_combo(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = KeyboardHandler()
    handler.handle({"type": "key_combo", "keys": ["ctrl", "c"]})
    assert mock_kb.press.call_count == 2
    assert mock_kb.release.call_count == 2


@patch("remodeck.handlers.keyboard.PynputKeyboard")
def test_text_input(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = KeyboardHandler()
    handler.handle({"type": "text_input", "text": "hello"})
    mock_kb.type.assert_called_once_with("hello")
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_keyboard.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Implement keyboard handler**

Write `remodeck-server/remodeck/handlers/keyboard.py`:
```python
from pynput.keyboard import Controller as PynputKeyboard, Key

SPECIAL_KEYS = {
    "enter": Key.enter,
    "tab": Key.tab,
    "esc": Key.esc,
    "escape": Key.esc,
    "backspace": Key.backspace,
    "delete": Key.delete,
    "space": Key.space,
    "up": Key.up,
    "down": Key.down,
    "left": Key.left,
    "right": Key.right,
    "home": Key.home,
    "end": Key.end,
    "page_up": Key.page_up,
    "page_down": Key.page_down,
    "ctrl": Key.ctrl_l,
    "alt": Key.alt_l,
    "shift": Key.shift_l,
    "cmd": Key.cmd,
    "super": Key.cmd,
    "f1": Key.f1,
    "f2": Key.f2,
    "f3": Key.f3,
    "f4": Key.f4,
    "f5": Key.f5,
    "f6": Key.f6,
    "f7": Key.f7,
    "f8": Key.f8,
    "f9": Key.f9,
    "f10": Key.f10,
    "f11": Key.f11,
    "f12": Key.f12,
}


def _resolve_key(key_name: str):
    """Convert a key name string to a pynput key."""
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
            keys = [_resolve_key(k) for k in message["keys"]]
            for k in keys:
                self._keyboard.press(k)
            for k in reversed(keys):
                self._keyboard.release(k)

        elif msg_type == "text_input":
            self._keyboard.type(message["text"])
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_keyboard.py -v`
Expected: 4 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/handlers/keyboard.py remodeck-server/tests/test_keyboard.py
git commit -m "feat(server): add keyboard handler with special keys + combos"
```

---

### Task 7: Media Handler

**Files:**
- Create: `remodeck-server/remodeck/handlers/media.py`
- Create: `remodeck-server/tests/test_media.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_media.py`:
```python
from unittest.mock import MagicMock, patch
from remodeck.handlers.media import MediaHandler


@patch("remodeck.handlers.media.PynputKeyboard")
def test_play_pause(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "play_pause"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.media.PynputKeyboard")
def test_next_track(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "next"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.media.PynputKeyboard")
def test_prev_track(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "prev"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.media.PynputKeyboard")
def test_vol_up(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "vol_up"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.media.PynputKeyboard")
def test_vol_down(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "vol_down"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.media.PynputKeyboard")
def test_mute(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "mute"})
    mock_kb.press.assert_called_once()
    mock_kb.release.assert_called_once()


@patch("remodeck.handlers.media.PynputKeyboard")
def test_unknown_action_ignored(mock_kb_cls):
    mock_kb = MagicMock()
    mock_kb_cls.return_value = mock_kb
    handler = MediaHandler()
    handler.handle({"type": "media", "action": "unknown"})
    mock_kb.press.assert_not_called()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_media.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Implement media handler**

Write `remodeck-server/remodeck/handlers/media.py`:
```python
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
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_media.py -v`
Expected: 7 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/handlers/media.py remodeck-server/tests/test_media.py
git commit -m "feat(server): add media handler (play/pause, volume, track control)"
```

---

### Task 8: Clipboard Handler

**Files:**
- Create: `remodeck-server/remodeck/handlers/clipboard.py`
- Create: `remodeck-server/tests/test_clipboard.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_clipboard.py`:
```python
from unittest.mock import patch, MagicMock
from remodeck.handlers.clipboard import ClipboardHandler


@patch("remodeck.handlers.clipboard.pyperclip")
def test_receive_clipboard_from_phone(mock_pyperclip):
    handler = ClipboardHandler()
    handler.handle({"type": "clipboard_sync", "text": "hello from phone"})
    mock_pyperclip.copy.assert_called_once_with("hello from phone")


@patch("remodeck.handlers.clipboard.pyperclip")
def test_receive_empty_clipboard(mock_pyperclip):
    handler = ClipboardHandler()
    handler.handle({"type": "clipboard_sync", "text": ""})
    mock_pyperclip.copy.assert_called_once_with("")


@patch("remodeck.handlers.clipboard.pyperclip")
def test_poll_clipboard_detects_change(mock_pyperclip):
    mock_pyperclip.paste.return_value = "new text"
    handler = ClipboardHandler()
    handler._last_clipboard = "old text"
    changed, text = handler.poll_clipboard()
    assert changed is True
    assert text == "new text"


@patch("remodeck.handlers.clipboard.pyperclip")
def test_poll_clipboard_no_change(mock_pyperclip):
    mock_pyperclip.paste.return_value = "same"
    handler = ClipboardHandler()
    handler._last_clipboard = "same"
    changed, text = handler.poll_clipboard()
    assert changed is False
    assert text == "same"


@patch("remodeck.handlers.clipboard.pyperclip")
def test_poll_clipboard_exception_returns_no_change(mock_pyperclip):
    mock_pyperclip.paste.side_effect = Exception("no clipboard")
    handler = ClipboardHandler()
    changed, text = handler.poll_clipboard()
    assert changed is False
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && pip install pyperclip && python -m pytest tests/test_clipboard.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Implement clipboard handler**

Write `remodeck-server/remodeck/handlers/clipboard.py`:
```python
import pyperclip


class ClipboardHandler:
    def __init__(self):
        self._last_clipboard: str = ""
        try:
            self._last_clipboard = pyperclip.paste()
        except Exception:
            pass

    def handle(self, message: dict) -> None:
        """Receive clipboard text from phone and set it on PC."""
        text = message.get("text", "")
        pyperclip.copy(text)
        self._last_clipboard = text

    def poll_clipboard(self) -> tuple[bool, str]:
        """Check if PC clipboard has changed. Returns (changed, current_text)."""
        try:
            current = pyperclip.paste()
        except Exception:
            return False, self._last_clipboard
        changed = current != self._last_clipboard
        if changed:
            self._last_clipboard = current
        return changed, current
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_clipboard.py -v`
Expected: 5 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/handlers/clipboard.py remodeck-server/tests/test_clipboard.py
git commit -m "feat(server): add clipboard handler with poll detection"
```

---

## Phase 3: PC Server — WebSocket Server + Main (Tasks 9-10)

### Task 9: WebSocket Server

**Files:**
- Create: `remodeck-server/remodeck/server.py`
- Create: `remodeck-server/tests/test_server_integration.py`

- [ ] **Step 1: Write failing test**

Write `remodeck-server/tests/test_server_integration.py`:
```python
import asyncio
import json
import pytest
import websockets
from remodeck.server import RemoDeckServer
from remodeck.config import Config


@pytest.fixture
def config():
    return Config(port=18765, heartbeat_interval=1, heartbeat_timeout=1)


@pytest.mark.asyncio
async def test_server_starts_and_accepts_connection(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        # Server should send auth_required
        msg = json.loads(await ws.recv())
        assert msg["type"] == "auth_required"
        assert "pin" not in msg  # PIN is shown on server terminal, not sent

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass


@pytest.mark.asyncio
async def test_server_auth_flow(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)

    pin = server.get_current_pin()
    assert pin is not None

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        await ws.recv()  # auth_required
        await ws.send(json.dumps({"type": "auth", "pin": pin}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "connected"
        assert "hostname" in msg
        assert "os" in msg

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass


@pytest.mark.asyncio
async def test_server_rejects_wrong_pin(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        await ws.recv()  # auth_required
        await ws.send(json.dumps({"type": "auth", "pin": "0000"}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "error"
        assert "pin" in msg["message"].lower() or "auth" in msg["message"].lower()

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && pip install websockets pytest-asyncio && python -m pytest tests/test_server_integration.py -v`
Expected: FAIL with `ModuleNotFoundError`

- [ ] **Step 3: Implement WebSocket server**

Write `remodeck-server/remodeck/server.py`:
```python
import asyncio
import json
import platform
import socket
import logging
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
    def __init__(self, config: Config):
        self._config = config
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

    def get_current_pin(self) -> str | None:
        return self._auth.current_pin

    async def start(self):
        self._running = True
        self._server = await serve(
            self._handle_client,
            self._config.host,
            self._config.port,
        )
        clipboard_task = asyncio.create_task(self._clipboard_poll_loop())
        try:
            await asyncio.Future()  # run forever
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

    async def _handle_client(self, websocket):
        await websocket.send(json.dumps({"type": "auth_required"}))

        try:
            auth_msg = await asyncio.wait_for(websocket.recv(), timeout=30)
            data = json.loads(auth_msg)

            if data.get("type") != "auth" or not self._auth.verify(data.get("pin", "")):
                await websocket.send(json.dumps({
                    "type": "error",
                    "message": "Authentication failed: invalid PIN",
                }))
                return

            # Re-generate PIN for next connection
            self._auth.generate_pin()

            hostname = socket.gethostname()
            os_name = platform.system().lower()
            if os_name == "darwin":
                os_name = "macos"

            await websocket.send(json.dumps({
                "type": "connected",
                "hostname": hostname,
                "os": os_name,
            }))

            self._authenticated_clients.add(websocket)
            await self._message_loop(websocket)

        except asyncio.TimeoutError:
            await websocket.send(json.dumps({
                "type": "error",
                "message": "Authentication timeout",
            }))
        except Exception as e:
            logger.error(f"Client error: {e}")
        finally:
            self._authenticated_clients.discard(websocket)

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
                await websocket.send(json.dumps({
                    "type": "error",
                    "message": str(e),
                }))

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
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_server_integration.py -v`
Expected: 3 passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/remodeck/server.py remodeck-server/tests/test_server_integration.py
git commit -m "feat(server): add WebSocket server with auth flow and clipboard sync"
```

---

### Task 10: Main Entry Point

**Files:**
- Create: `remodeck-server/main.py`

- [ ] **Step 1: Implement main.py**

Write `remodeck-server/main.py`:
```python
#!/usr/bin/env python3
"""RemoDeck Server - Remote control your PC from your phone."""
import asyncio
import logging
import sys

from remodeck.config import Config
from remodeck.discovery import get_local_ip, build_ws_url, generate_qr_text
from remodeck.server import RemoDeckServer


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

    config = Config()
    ip = get_local_ip()
    url = build_ws_url(ip, config.port)

    print("\n" + "=" * 50)
    print("  RemoDeck Server v0.1.0")
    print("=" * 50)
    print(f"\n  Connect to: {url}")
    print(f"\n  Scan this QR code with RemoDeck app:\n")
    print(generate_qr_text(url))

    server = RemoDeckServer(config)
    pin = server.get_current_pin()
    print(f"  PIN: {pin}")
    print(f"\n  Waiting for connection...")
    print("  Press Ctrl+C to stop\n")

    try:
        asyncio.run(server.start())
    except KeyboardInterrupt:
        print("\n  Server stopped.")
        sys.exit(0)


if __name__ == "__main__":
    main()
```

- [ ] **Step 2: Smoke test — start and stop server**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && timeout 3 python main.py || true`
Expected: Server starts, shows QR code and PIN, then exits on timeout

- [ ] **Step 3: Run all server tests**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/ -v`
Expected: All tests pass

- [ ] **Step 4: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/main.py
git commit -m "feat(server): add main entry point with QR code display"
```

---

## Phase 4: Flutter App — Core (Tasks 11-14)

### Task 11: Flutter Project Setup

**Files:**
- Create: `remodeck-app/` (Flutter project)
- Modify: `remodeck-app/pubspec.yaml`

- [ ] **Step 1: Create Flutter project**

```bash
cd /Users/kugeraihikaru/アプリ/app5
flutter create --org com.remodeck --project-name remodeck remodeck-app
```

- [ ] **Step 2: Add dependencies to pubspec.yaml**

Replace the `dependencies` and `dev_dependencies` sections in `remodeck-app/pubspec.yaml`:

```yaml
dependencies:
  flutter:
    sdk: flutter
  web_socket_channel: ^3.0.0
  mobile_scanner: ^5.0.0
  shared_preferences: ^2.3.0
  vibration: ^2.0.0
  google_mobile_ads: ^5.0.0

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0
```

- [ ] **Step 3: Install dependencies**

```bash
cd /Users/kugeraihikaru/アプリ/app5/remodeck-app
flutter pub get
```

- [ ] **Step 4: Verify project builds**

```bash
cd /Users/kugeraihikaru/アプリ/app5/remodeck-app
flutter analyze
```

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/
git commit -m "feat(app): initialize Flutter project with dependencies"
```

---

### Task 12: Message Model

**Files:**
- Create: `remodeck-app/lib/models/message.dart`
- Create: `remodeck-app/test/models/message_test.dart`

- [ ] **Step 1: Write failing test**

Write `remodeck-app/test/models/message_test.dart`:
```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';

void main() {
  group('RemoDeckMessage', () {
    test('mouseMove creates correct JSON', () {
      final msg = RemoDeckMessage.mouseMove(10.5, -3.2);
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_move');
      expect(json['dx'], 10.5);
      expect(json['dy'], -3.2);
    });

    test('mouseClick creates correct JSON', () {
      final msg = RemoDeckMessage.mouseClick('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_click');
      expect(json['button'], 'left');
    });

    test('mouseDoubleClick creates correct JSON', () {
      final msg = RemoDeckMessage.mouseDoubleClick('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_double_click');
      expect(json['button'], 'left');
    });

    test('scroll creates correct JSON', () {
      final msg = RemoDeckMessage.scroll(0, -3);
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'scroll');
      expect(json['dx'], 0);
      expect(json['dy'], -3);
    });

    test('mouseDown creates correct JSON', () {
      final msg = RemoDeckMessage.mouseDown('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_down');
      expect(json['button'], 'left');
    });

    test('mouseUp creates correct JSON', () {
      final msg = RemoDeckMessage.mouseUp('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_up');
      expect(json['button'], 'left');
    });

    test('keyPress creates correct JSON', () {
      final msg = RemoDeckMessage.keyPress('a');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'key_press');
      expect(json['key'], 'a');
    });

    test('keyCombo creates correct JSON', () {
      final msg = RemoDeckMessage.keyCombo(['ctrl', 'c']);
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'key_combo');
      expect(json['keys'], ['ctrl', 'c']);
    });

    test('media creates correct JSON', () {
      final msg = RemoDeckMessage.media('play_pause');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'media');
      expect(json['action'], 'play_pause');
    });

    test('textInput creates correct JSON', () {
      final msg = RemoDeckMessage.textInput('hello world');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'text_input');
      expect(json['text'], 'hello world');
    });

    test('clipboardSync creates correct JSON', () {
      final msg = RemoDeckMessage.clipboardSync('copied text');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'clipboard_sync');
      expect(json['text'], 'copied text');
    });

    test('auth creates correct JSON', () {
      final msg = RemoDeckMessage.auth('1234');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'auth');
      expect(json['pin'], '1234');
    });

    test('ping creates correct JSON', () {
      final msg = RemoDeckMessage.ping();
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'ping');
    });
  });

  group('ServerMessage', () {
    test('parses connected message', () {
      final msg = ServerMessage.fromJson('{"type":"connected","hostname":"MacBook","os":"macos"}');
      expect(msg.type, 'connected');
      expect(msg.hostname, 'MacBook');
      expect(msg.os, 'macos');
    });

    test('parses pong', () {
      final msg = ServerMessage.fromJson('{"type":"pong"}');
      expect(msg.type, 'pong');
    });

    test('parses error', () {
      final msg = ServerMessage.fromJson('{"type":"error","message":"bad pin"}');
      expect(msg.type, 'error');
      expect(msg.error, 'bad pin');
    });

    test('parses clipboard_sync', () {
      final msg = ServerMessage.fromJson('{"type":"clipboard_sync","text":"from pc"}');
      expect(msg.type, 'clipboard_sync');
      expect(msg.clipboardText, 'from pc');
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/models/message_test.dart`
Expected: FAIL — file does not exist

- [ ] **Step 3: Implement message model**

Create directory and write `remodeck-app/lib/models/message.dart`:
```dart
import 'dart:convert';

class RemoDeckMessage {
  final Map<String, dynamic> _data;

  RemoDeckMessage._(this._data);

  factory RemoDeckMessage.mouseMove(double dx, double dy) =>
      RemoDeckMessage._({"type": "mouse_move", "dx": dx, "dy": dy});

  factory RemoDeckMessage.mouseClick(String button) =>
      RemoDeckMessage._({"type": "mouse_click", "button": button});

  factory RemoDeckMessage.mouseDoubleClick(String button) =>
      RemoDeckMessage._({"type": "mouse_double_click", "button": button});

  factory RemoDeckMessage.scroll(double dx, double dy) =>
      RemoDeckMessage._({"type": "scroll", "dx": dx, "dy": dy});

  factory RemoDeckMessage.mouseDown(String button) =>
      RemoDeckMessage._({"type": "mouse_down", "button": button});

  factory RemoDeckMessage.mouseUp(String button) =>
      RemoDeckMessage._({"type": "mouse_up", "button": button});

  factory RemoDeckMessage.keyPress(String key) =>
      RemoDeckMessage._({"type": "key_press", "key": key});

  factory RemoDeckMessage.keyCombo(List<String> keys) =>
      RemoDeckMessage._({"type": "key_combo", "keys": keys});

  factory RemoDeckMessage.media(String action) =>
      RemoDeckMessage._({"type": "media", "action": action});

  factory RemoDeckMessage.textInput(String text) =>
      RemoDeckMessage._({"type": "text_input", "text": text});

  factory RemoDeckMessage.clipboardSync(String text) =>
      RemoDeckMessage._({"type": "clipboard_sync", "text": text});

  factory RemoDeckMessage.auth(String pin) =>
      RemoDeckMessage._({"type": "auth", "pin": pin});

  factory RemoDeckMessage.ping() => RemoDeckMessage._({"type": "ping"});

  String toJson() => jsonEncode(_data);
}

class ServerMessage {
  final String type;
  final String? hostname;
  final String? os;
  final String? error;
  final String? clipboardText;

  ServerMessage._({
    required this.type,
    this.hostname,
    this.os,
    this.error,
    this.clipboardText,
  });

  factory ServerMessage.fromJson(String raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return ServerMessage._(
      type: data["type"] as String,
      hostname: data["hostname"] as String?,
      os: data["os"] as String?,
      error: data["message"] as String?,
      clipboardText: data["text"] as String?,
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/models/message_test.dart`
Expected: All tests passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/models/ remodeck-app/test/models/
git commit -m "feat(app): add message model with JSON serialization"
```

---

### Task 13: WebSocket Service

**Files:**
- Create: `remodeck-app/lib/services/websocket_service.dart`
- Create: `remodeck-app/test/services/websocket_service_test.dart`

- [ ] **Step 1: Write failing test**

Write `remodeck-app/test/services/websocket_service_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/websocket_service.dart';

void main() {
  group('ConnectionState', () {
    test('initial state is disconnected', () {
      expect(ConnectionStatus.disconnected.name, 'disconnected');
    });

    test('all states exist', () {
      expect(ConnectionStatus.values.length, 4);
      expect(ConnectionStatus.values, contains(ConnectionStatus.disconnected));
      expect(ConnectionStatus.values, contains(ConnectionStatus.connecting));
      expect(ConnectionStatus.values, contains(ConnectionStatus.authenticating));
      expect(ConnectionStatus.values, contains(ConnectionStatus.connected));
    });
  });

  group('WebSocketService', () {
    test('initial status is disconnected', () {
      final service = WebSocketService();
      expect(service.status, ConnectionStatus.disconnected);
    });

    test('statusStream emits states', () {
      final service = WebSocketService();
      expectLater(
        service.statusStream,
        emitsInOrder([ConnectionStatus.disconnected]),
      );
      service.dispose();
    });

    test('connect to invalid address updates status', () async {
      final service = WebSocketService();
      final states = <ConnectionStatus>[];
      service.statusStream.listen(states.add);

      // This should fail to connect and return to disconnected
      await service.connect('ws://invalid-host-that-does-not-exist:99999');
      await Future.delayed(Duration(milliseconds: 500));

      expect(states, contains(ConnectionStatus.connecting));
      expect(service.status, ConnectionStatus.disconnected);

      service.dispose();
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/services/websocket_service_test.dart`
Expected: FAIL — file does not exist

- [ ] **Step 3: Implement WebSocket service**

Write `remodeck-app/lib/services/websocket_service.dart`:
```dart
import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:remodeck/models/message.dart';

enum ConnectionStatus { disconnected, connecting, authenticating, connected }

class WebSocketService {
  WebSocketChannel? _channel;
  ConnectionStatus _status = ConnectionStatus.disconnected;
  final _statusController = StreamController<ConnectionStatus>.broadcast();
  final _messageController = StreamController<ServerMessage>.broadcast();
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  String? _lastUrl;
  int _reconnectAttempts = 0;
  static const _maxReconnectDelay = 30;

  ConnectionStatus get status => _status;
  Stream<ConnectionStatus> get statusStream => _statusController.stream;
  Stream<ServerMessage> get messageStream => _messageController.stream;

  void _setStatus(ConnectionStatus status) {
    _status = status;
    _statusController.add(status);
  }

  Future<void> connect(String url) async {
    _lastUrl = url;
    _reconnectAttempts = 0;
    await _doConnect(url);
  }

  Future<void> _doConnect(String url) async {
    _setStatus(ConnectionStatus.connecting);
    try {
      final uri = Uri.parse(url);
      _channel = WebSocketChannel.connect(uri);
      await _channel!.ready;
      _setStatus(ConnectionStatus.authenticating);

      _channel!.stream.listen(
        (data) {
          try {
            final msg = ServerMessage.fromJson(data as String);
            _messageController.add(msg);
            if (msg.type == 'connected') {
              _setStatus(ConnectionStatus.connected);
              _reconnectAttempts = 0;
              _startHeartbeat();
            }
          } catch (e) {
            // ignore malformed messages
          }
        },
        onDone: () {
          _setStatus(ConnectionStatus.disconnected);
          _stopHeartbeat();
          _scheduleReconnect();
        },
        onError: (_) {
          _setStatus(ConnectionStatus.disconnected);
          _stopHeartbeat();
          _scheduleReconnect();
        },
      );
    } catch (e) {
      _setStatus(ConnectionStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void send(RemoDeckMessage message) {
    _channel?.sink.add(message.toJson());
  }

  void authenticate(String pin) {
    send(RemoDeckMessage.auth(pin));
  }

  void _startHeartbeat() {
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      send(RemoDeckMessage.ping());
    });
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  void _scheduleReconnect() {
    if (_lastUrl == null) return;
    _reconnectAttempts++;
    final delay = (_reconnectAttempts * _reconnectAttempts)
        .clamp(1, _maxReconnectDelay);
    _reconnectTimer = Timer(Duration(seconds: delay), () {
      if (_status == ConnectionStatus.disconnected && _lastUrl != null) {
        _doConnect(_lastUrl!);
      }
    });
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _stopHeartbeat();
    _lastUrl = null;
    _channel?.sink.close();
    _setStatus(ConnectionStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _statusController.close();
    _messageController.close();
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/services/websocket_service_test.dart`
Expected: All tests passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/services/websocket_service.dart remodeck-app/test/services/
git commit -m "feat(app): add WebSocket service with reconnection and heartbeat"
```

---

### Task 14: Connection Store + Settings Store

**Files:**
- Create: `remodeck-app/lib/services/connection_store.dart`
- Create: `remodeck-app/lib/services/settings_store.dart`
- Create: `remodeck-app/lib/services/pro_service.dart`

- [ ] **Step 1: Implement connection store**

Write `remodeck-app/lib/services/connection_store.dart`:
```dart
import 'package:shared_preferences/shared_preferences.dart';

class ConnectionStore {
  static const _keyHistory = 'connection_history';
  static const _keyLastUrl = 'last_url';

  final SharedPreferences _prefs;

  ConnectionStore(this._prefs);

  String? get lastUrl => _prefs.getString(_keyLastUrl);

  List<String> get history {
    return _prefs.getStringList(_keyHistory) ?? [];
  }

  Future<void> saveConnection(String url) async {
    await _prefs.setString(_keyLastUrl, url);
    final list = history;
    list.remove(url);
    list.insert(0, url);
    if (list.length > 10) list.removeLast();
    await _prefs.setStringList(_keyHistory, list);
  }

  Future<void> clearHistory() async {
    await _prefs.remove(_keyHistory);
    await _prefs.remove(_keyLastUrl);
  }
}
```

- [ ] **Step 2: Implement settings store**

Write `remodeck-app/lib/services/settings_store.dart`:
```dart
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  static const _keySensitivity = 'mouse_sensitivity';
  static const _keyAcceleration = 'mouse_acceleration';
  static const _keyDarkMode = 'dark_mode';

  final SharedPreferences _prefs;

  SettingsStore(this._prefs);

  double get sensitivity => _prefs.getDouble(_keySensitivity) ?? 1.0;
  bool get acceleration => _prefs.getBool(_keyAcceleration) ?? true;
  bool get darkMode => _prefs.getBool(_keyDarkMode) ?? false;

  Future<void> setSensitivity(double value) =>
      _prefs.setDouble(_keySensitivity, value);
  Future<void> setAcceleration(bool value) =>
      _prefs.setBool(_keyAcceleration, value);
  Future<void> setDarkMode(bool value) =>
      _prefs.setBool(_keyDarkMode, value);
}
```

- [ ] **Step 3: Implement pro service stub**

Write `remodeck-app/lib/services/pro_service.dart`:
```dart
import 'package:shared_preferences/shared_preferences.dart';

class ProService {
  static const _keyIsPro = 'is_pro';
  final SharedPreferences _prefs;

  ProService(this._prefs);

  bool get isPro => _prefs.getBool(_keyIsPro) ?? false;

  /// Call after successful in-app purchase
  Future<void> activatePro() => _prefs.setBool(_keyIsPro, true);

  /// For debug/testing only
  Future<void> deactivatePro() => _prefs.setBool(_keyIsPro, false);
}
```

- [ ] **Step 4: Run all Flutter tests**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test`
Expected: All tests passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/services/
git commit -m "feat(app): add connection store, settings store, and pro service"
```

---

## Phase 5: Flutter App — UI Widgets (Tasks 15-20)

### Task 15: Trackpad Widget

**Files:**
- Create: `remodeck-app/lib/widgets/trackpad.dart`
- Create: `remodeck-app/test/widgets/trackpad_test.dart`

- [ ] **Step 1: Write failing test**

Write `remodeck-app/test/widgets/trackpad_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/trackpad.dart';

void main() {
  group('Trackpad', () {
    test('renders touch area', () async {
      final messages = <String>[];

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Trackpad(onMessage: messages.add),
        ),
      ));

      expect(find.byType(Trackpad), findsOneWidget);
    });
  });
}

// Note: Full gesture tests require integration tests on a real device
// because GestureDetector behavior differs in test environment.
// Unit tests verify the widget renders; gesture behavior is verified
// manually and in integration tests (Task 23).
```

Actually, widget tests for gesture-heavy widgets are better tested with a helper. Let me simplify:

Write `remodeck-app/test/widgets/trackpad_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/trackpad.dart';

void main() {
  testWidgets('Trackpad renders with click buttons', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Trackpad(onMessage: (_) {}),
      ),
    ));

    expect(find.byType(Trackpad), findsOneWidget);
    // Should have left, middle, right click buttons
    expect(find.byIcon(Icons.mouse), findsWidgets);
  });

  testWidgets('Trackpad left click button sends message', (tester) async {
    String? lastMessage;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Trackpad(onMessage: (msg) => lastMessage = msg),
      ),
    ));

    // Find and tap the left click button
    final leftBtn = find.byKey(const Key('btn_left_click'));
    expect(leftBtn, findsOneWidget);
    await tester.tap(leftBtn);
    await tester.pump();

    expect(lastMessage, isNotNull);
    expect(lastMessage!, contains('mouse_click'));
    expect(lastMessage!, contains('left'));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/widgets/trackpad_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement trackpad widget**

Write `remodeck-app/lib/widgets/trackpad.dart`:
```dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';

class Trackpad extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;
  final double sensitivity;

  const Trackpad({
    super.key,
    required this.onMessage,
    this.sensitivity = 1.0,
  });

  @override
  State<Trackpad> createState() => _TrackpadState();
}

class _TrackpadState extends State<Trackpad> {
  DateTime? _lastSend;
  static const _minSendInterval = Duration(milliseconds: 16); // ~60fps
  bool _isDragging = false;
  int _pointerCount = 0;
  Timer? _tapTimer;

  void _sendMessage(RemoDeckMessage msg) {
    widget.onMessage(msg.toJson());
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointerCount++;
  }

  void _onPointerUp(PointerUpEvent event) {
    _pointerCount--;
    if (_pointerCount < 0) _pointerCount = 0;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final now = DateTime.now();
    if (_lastSend != null && now.difference(_lastSend!) < _minSendInterval) {
      return;
    }
    _lastSend = now;

    final dx = details.delta.dx * widget.sensitivity;
    final dy = details.delta.dy * widget.sensitivity;

    if (dx.abs() < 0.5 && dy.abs() < 0.5) return; // noise filter

    if (_isDragging) {
      _sendMessage(RemoDeckMessage.mouseMove(dx, dy));
    } else if (_pointerCount >= 2) {
      _sendMessage(RemoDeckMessage.scroll(0, -dy / 10));
    } else {
      _sendMessage(RemoDeckMessage.mouseMove(dx, dy));
    }
  }

  void _onTap() {
    _sendMessage(RemoDeckMessage.mouseClick('left'));
  }

  void _onDoubleTap() {
    _sendMessage(RemoDeckMessage.mouseDoubleClick('left'));
  }

  void _onLongPressStart(LongPressStartDetails details) {
    _isDragging = true;
    _sendMessage(RemoDeckMessage.mouseDown('left'));
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    _isDragging = false;
    _sendMessage(RemoDeckMessage.mouseUp('left'));
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    final now = DateTime.now();
    if (_lastSend != null && now.difference(_lastSend!) < _minSendInterval) {
      return;
    }
    _lastSend = now;
    final dx = details.offsetFromOrigin.dx * 0.1 * widget.sensitivity;
    final dy = details.offsetFromOrigin.dy * 0.1 * widget.sensitivity;
    _sendMessage(RemoDeckMessage.mouseMove(dx, dy));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerUp: _onPointerUp,
            child: GestureDetector(
              onPanUpdate: _onPanUpdate,
              onTap: _onTap,
              onDoubleTap: _onDoubleTap,
              onLongPressStart: _onLongPressStart,
              onLongPressEnd: _onLongPressEnd,
              onLongPressMoveUpdate: _onLongPressMoveUpdate,
              child: Container(
                color: Colors.transparent,
                width: double.infinity,
              ),
            ),
          ),
        ),
        _buildClickButtons(),
      ],
    );
  }

  Widget _buildClickButtons() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _ClickButton(
              key: const Key('btn_left_click'),
              icon: Icons.mouse,
              label: 'L',
              onTap: () => _sendMessage(RemoDeckMessage.mouseClick('left')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ClickButton(
              key: const Key('btn_middle_click'),
              icon: Icons.mouse,
              label: 'M',
              onTap: () => _sendMessage(RemoDeckMessage.mouseClick('middle')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _ClickButton(
              key: const Key('btn_right_click'),
              icon: Icons.mouse,
              label: 'R',
              onTap: () => _sendMessage(RemoDeckMessage.mouseClick('right')),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClickButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ClickButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Icon(icon, size: 20),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/widgets/trackpad_test.dart`
Expected: All tests passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/widgets/trackpad.dart remodeck-app/test/widgets/
git commit -m "feat(app): add trackpad widget with gestures and click buttons"
```

---

### Task 16: Keyboard Panel Widget

**Files:**
- Create: `remodeck-app/lib/widgets/keyboard_panel.dart`
- Create: `remodeck-app/lib/widgets/shortcut_grid.dart`
- Create: `remodeck-app/test/widgets/keyboard_panel_test.dart`

- [ ] **Step 1: Write failing test**

Write `remodeck-app/test/widgets/keyboard_panel_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/keyboard_panel.dart';

void main() {
  testWidgets('KeyboardPanel renders text field and special keys', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KeyboardPanel(onMessage: (_) {}, isPro: false),
      ),
    ));

    expect(find.byType(KeyboardPanel), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    // Special keys should be visible
    expect(find.text('Enter'), findsOneWidget);
    expect(find.text('Tab'), findsOneWidget);
    expect(find.text('Esc'), findsOneWidget);
  });

  testWidgets('KeyboardPanel sends text input on submit', (tester) async {
    String? lastMessage;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KeyboardPanel(
          onMessage: (msg) => lastMessage = msg,
          isPro: false,
        ),
      ),
    ));

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();

    expect(lastMessage, isNotNull);
    expect(lastMessage!, contains('text_input'));
    expect(lastMessage!, contains('hello'));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/widgets/keyboard_panel_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement shortcut grid**

Write `remodeck-app/lib/widgets/shortcut_grid.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';

class ShortcutItem {
  final String label;
  final List<String> keys;

  const ShortcutItem(this.label, this.keys);
}

const defaultShortcuts = [
  ShortcutItem('Copy', ['ctrl', 'c']),
  ShortcutItem('Paste', ['ctrl', 'v']),
  ShortcutItem('Undo', ['ctrl', 'z']),
  ShortcutItem('Cut', ['ctrl', 'x']),
  ShortcutItem('Redo', ['ctrl', 'shift', 'z']),
  ShortcutItem('Save', ['ctrl', 's']),
  ShortcutItem('Select All', ['ctrl', 'a']),
  ShortcutItem('Find', ['ctrl', 'f']),
];

class ShortcutGrid extends StatelessWidget {
  final void Function(String jsonMessage) onMessage;
  final bool isPro;

  const ShortcutGrid({
    super.key,
    required this.onMessage,
    required this.isPro,
  });

  @override
  Widget build(BuildContext context) {
    final shortcuts = isPro ? defaultShortcuts : defaultShortcuts.take(3).toList();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final sc in shortcuts)
          ActionChip(
            label: Text(sc.label),
            onPressed: () {
              final msg = RemoDeckMessage.keyCombo(sc.keys);
              onMessage(msg.toJson());
            },
          ),
        if (!isPro)
          ActionChip(
            label: const Text('Pro: more shortcuts'),
            onPressed: null,
            avatar: const Icon(Icons.lock, size: 16),
          ),
      ],
    );
  }
}
```

- [ ] **Step 4: Implement keyboard panel**

Write `remodeck-app/lib/widgets/keyboard_panel.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/widgets/shortcut_grid.dart';

class KeyboardPanel extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;
  final bool isPro;

  const KeyboardPanel({
    super.key,
    required this.onMessage,
    required this.isPro,
  });

  @override
  State<KeyboardPanel> createState() => _KeyboardPanelState();
}

class _KeyboardPanelState extends State<KeyboardPanel> {
  final _textController = TextEditingController();

  void _sendMessage(RemoDeckMessage msg) {
    widget.onMessage(msg.toJson());
  }

  void _onTextSubmitted(String text) {
    if (text.isNotEmpty) {
      _sendMessage(RemoDeckMessage.textInput(text));
      _textController.clear();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _textController,
            decoration: const InputDecoration(
              hintText: 'Type and press send...',
              border: OutlineInputBorder(),
              suffixIcon: Icon(Icons.send),
            ),
            textInputAction: TextInputAction.send,
            onSubmitted: _onTextSubmitted,
          ),
          const SizedBox(height: 16),
          const Text('Special Keys',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _buildSpecialKeys(),
          const SizedBox(height: 16),
          const Text('Modifier Keys',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _buildModifierKeys(),
          const SizedBox(height: 16),
          const Text('Shortcuts',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ShortcutGrid(
            onMessage: widget.onMessage,
            isPro: widget.isPro,
          ),
        ],
      ),
    );
  }

  Widget _buildSpecialKeys() {
    final keys = [
      ('Enter', 'enter'),
      ('Tab', 'tab'),
      ('Esc', 'esc'),
      ('Backspace', 'backspace'),
      ('Delete', 'delete'),
      ('Space', 'space'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: keys.map((k) {
        return ElevatedButton(
          onPressed: () => _sendMessage(RemoDeckMessage.keyPress(k.$2)),
          child: Text(k.$1),
        );
      }).toList(),
    );
  }

  Widget _buildModifierKeys() {
    final keys = [
      ('Ctrl', 'ctrl'),
      ('Alt', 'alt'),
      ('Shift', 'shift'),
      ('Cmd', 'cmd'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: keys.map((k) {
        return OutlinedButton(
          onPressed: () => _sendMessage(RemoDeckMessage.keyPress(k.$2)),
          child: Text(k.$1),
        );
      }).toList(),
    );
  }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/widgets/keyboard_panel_test.dart`
Expected: All tests passed

- [ ] **Step 6: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/widgets/keyboard_panel.dart remodeck-app/lib/widgets/shortcut_grid.dart remodeck-app/test/widgets/keyboard_panel_test.dart
git commit -m "feat(app): add keyboard panel with special keys and shortcuts"
```

---

### Task 17: Media Panel Widget

**Files:**
- Create: `remodeck-app/lib/widgets/media_panel.dart`
- Create: `remodeck-app/test/widgets/media_panel_test.dart`

- [ ] **Step 1: Write failing test**

Write `remodeck-app/test/widgets/media_panel_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/media_panel.dart';

void main() {
  testWidgets('MediaPanel renders play/pause and volume', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaPanel(onMessage: (_) {}),
      ),
    ));

    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.skip_previous), findsOneWidget);
    expect(find.byIcon(Icons.skip_next), findsOneWidget);
    expect(find.byIcon(Icons.volume_mute), findsOneWidget);
  });

  testWidgets('MediaPanel play button sends message', (tester) async {
    String? lastMessage;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaPanel(onMessage: (msg) => lastMessage = msg),
      ),
    ));

    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    expect(lastMessage, isNotNull);
    expect(lastMessage!, contains('media'));
    expect(lastMessage!, contains('play_pause'));
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/widgets/media_panel_test.dart`
Expected: FAIL

- [ ] **Step 3: Implement media panel**

Write `remodeck-app/lib/widgets/media_panel.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';

class MediaPanel extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;

  const MediaPanel({super.key, required this.onMessage});

  @override
  State<MediaPanel> createState() => _MediaPanelState();
}

class _MediaPanelState extends State<MediaPanel> {
  double _volume = 0.5;

  void _send(String action) {
    widget.onMessage(RemoDeckMessage.media(action).toJson());
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.music_note, size: 64, color: Colors.grey),
          const SizedBox(height: 48),
          // Playback controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                iconSize: 48,
                icon: const Icon(Icons.skip_previous),
                onPressed: () => _send('prev'),
              ),
              const SizedBox(width: 16),
              IconButton(
                iconSize: 64,
                icon: const Icon(Icons.play_arrow),
                onPressed: () => _send('play_pause'),
              ),
              const SizedBox(width: 16),
              IconButton(
                iconSize: 48,
                icon: const Icon(Icons.skip_next),
                onPressed: () => _send('next'),
              ),
            ],
          ),
          const SizedBox(height: 48),
          // Volume controls
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.volume_mute),
                onPressed: () => _send('mute'),
              ),
              IconButton(
                icon: const Icon(Icons.volume_down),
                onPressed: () => _send('vol_down'),
              ),
              Expanded(
                child: Slider(
                  value: _volume,
                  onChanged: (v) {
                    setState(() => _volume = v);
                    if (v > _volume) {
                      _send('vol_up');
                    } else {
                      _send('vol_down');
                    }
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.volume_up),
                onPressed: () => _send('vol_up'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test test/widgets/media_panel_test.dart`
Expected: All tests passed

- [ ] **Step 5: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/widgets/media_panel.dart remodeck-app/test/widgets/media_panel_test.dart
git commit -m "feat(app): add media panel with playback and volume controls"
```

---

### Task 18: Clipboard Panel + Service

**Files:**
- Create: `remodeck-app/lib/services/clipboard_service.dart`
- Create: `remodeck-app/lib/widgets/clipboard_panel.dart`

- [ ] **Step 1: Implement clipboard service**

Write `remodeck-app/lib/services/clipboard_service.dart`:
```dart
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';

class ClipboardService {
  String _lastClipboard = '';

  /// Check local clipboard and return sync message if changed
  Future<RemoDeckMessage?> checkAndSync() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text != _lastClipboard && text.isNotEmpty) {
      _lastClipboard = text;
      return RemoDeckMessage.clipboardSync(text);
    }
    return null;
  }

  /// Receive clipboard text from PC
  Future<void> receiveFromPC(String text) async {
    _lastClipboard = text;
    await Clipboard.setData(ClipboardData(text: text));
  }
}
```

- [ ] **Step 2: Implement clipboard panel**

Write `remodeck-app/lib/widgets/clipboard_panel.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';

class ClipboardPanel extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;
  final String? lastReceivedText;

  const ClipboardPanel({
    super.key,
    required this.onMessage,
    this.lastReceivedText,
  });

  @override
  State<ClipboardPanel> createState() => _ClipboardPanelState();
}

class _ClipboardPanelState extends State<ClipboardPanel> {
  String _localClipboard = '';

  Future<void> _syncToPC() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isNotEmpty) {
      setState(() => _localClipboard = text);
      widget.onMessage(RemoDeckMessage.clipboardSync(text).toJson());
    }
  }

  Future<void> _pasteFromPC() async {
    if (widget.lastReceivedText != null) {
      await Clipboard.setData(ClipboardData(text: widget.lastReceivedText!));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied from PC to clipboard')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Phone -> PC',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(_localClipboard.isEmpty
                      ? 'No clipboard content'
                      : _localClipboard,
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _syncToPC,
                    icon: const Icon(Icons.upload),
                    label: const Text('Send to PC'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('PC -> Phone',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(widget.lastReceivedText ?? 'No clipboard from PC',
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed:
                        widget.lastReceivedText != null ? _pasteFromPC : null,
                    icon: const Icon(Icons.download),
                    label: const Text('Copy to Phone'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 3: Run all Flutter tests**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test`
Expected: All tests passed

- [ ] **Step 4: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/services/clipboard_service.dart remodeck-app/lib/widgets/clipboard_panel.dart
git commit -m "feat(app): add clipboard service and panel for PC<->phone sync"
```

---

### Task 19: Connection Indicator Widget

**Files:**
- Create: `remodeck-app/lib/widgets/connection_indicator.dart`

- [ ] **Step 1: Implement connection indicator**

Write `remodeck-app/lib/widgets/connection_indicator.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:remodeck/services/websocket_service.dart';

class ConnectionIndicator extends StatelessWidget {
  final ConnectionStatus status;
  final VoidCallback? onTap;

  const ConnectionIndicator({
    super.key,
    required this.status,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (color, label, icon) = switch (status) {
      ConnectionStatus.connected => (Colors.green, 'Connected', Icons.wifi),
      ConnectionStatus.connecting => (Colors.orange, 'Connecting...', Icons.sync),
      ConnectionStatus.authenticating => (Colors.orange, 'Authenticating...', Icons.lock),
      ConnectionStatus.disconnected => (Colors.red, 'Disconnected', Icons.wifi_off),
    };

    return GestureDetector(
      onTap: status == ConnectionStatus.disconnected ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withAlpha(128)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status == ConnectionStatus.connecting ||
                status == ConnectionStatus.authenticating)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(icon, size: 14, color: color),
              ),
            Text(
              label,
              style: TextStyle(color: color, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/widgets/connection_indicator.dart
git commit -m "feat(app): add connection status indicator widget"
```

---

### Task 20: Connect Screen + Home Screen + App Shell

**Files:**
- Create: `remodeck-app/lib/screens/connect_screen.dart`
- Create: `remodeck-app/lib/screens/home_screen.dart`
- Create: `remodeck-app/lib/screens/settings_screen.dart`
- Create: `remodeck-app/lib/app.dart`
- Modify: `remodeck-app/lib/main.dart`

- [ ] **Step 1: Implement connect screen**

Write `remodeck-app/lib/screens/connect_screen.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class ConnectScreen extends StatefulWidget {
  final void Function(String url) onConnect;
  final List<String> history;

  const ConnectScreen({
    super.key,
    required this.onConnect,
    this.history = const [],
  });

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _urlController = TextEditingController();
  bool _scanning = false;

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _connect() {
    final url = _urlController.text.trim();
    if (url.isNotEmpty) {
      widget.onConnect(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cast_connected, size: 80, color: Colors.blue),
              const SizedBox(height: 16),
              const Text('RemoDeck',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Connect to your PC',
                  style: TextStyle(fontSize: 16, color: Colors.grey)),
              const SizedBox(height: 48),
              TextField(
                controller: _urlController,
                decoration: InputDecoration(
                  hintText: 'ws://192.168.x.x:8765',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: _connect,
                  ),
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => setState(() => _scanning = !_scanning),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(_scanning ? 'Close Scanner' : 'Scan QR Code'),
                ),
              ),
              if (_scanning) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: MobileScanner(
                      onDetect: (capture) {
                        final barcode = capture.barcodes.firstOrNull;
                        if (barcode?.rawValue != null) {
                          setState(() => _scanning = false);
                          widget.onConnect(barcode!.rawValue!);
                        }
                      },
                    ),
                  ),
                ),
              ],
              if (widget.history.isNotEmpty) ...[
                const SizedBox(height: 24),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Recent',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 8),
                ...widget.history.take(3).map((url) => ListTile(
                      leading: const Icon(Icons.history),
                      title: Text(url),
                      onTap: () => widget.onConnect(url),
                      dense: true,
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Implement PIN dialog**

Add to bottom of `remodeck-app/lib/screens/connect_screen.dart`:
```dart
class PinDialog extends StatefulWidget {
  const PinDialog({super.key});

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  final _pinController = TextEditingController();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter PIN'),
      content: TextField(
        controller: _pinController,
        keyboardType: TextInputType.number,
        maxLength: 4,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 32, letterSpacing: 12),
        decoration: const InputDecoration(
          hintText: '0000',
          counterText: '',
        ),
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _pinController.text),
          child: const Text('Connect'),
        ),
      ],
    );
  }
}
```

- [ ] **Step 3: Implement home screen**

Write `remodeck-app/lib/screens/home_screen.dart`:
```dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/services/websocket_service.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/widgets/trackpad.dart';
import 'package:remodeck/widgets/keyboard_panel.dart';
import 'package:remodeck/widgets/media_panel.dart';
import 'package:remodeck/widgets/clipboard_panel.dart';
import 'package:remodeck/widgets/connection_indicator.dart';

class HomeScreen extends StatefulWidget {
  final WebSocketService wsService;
  final ProService proService;
  final VoidCallback onDisconnect;

  const HomeScreen({
    super.key,
    required this.wsService,
    required this.proService,
    required this.onDisconnect,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTab = 0;
  String? _pcClipboard;
  late StreamSubscription _msgSub;
  late StreamSubscription _statusSub;
  ConnectionStatus _status = ConnectionStatus.connected;

  @override
  void initState() {
    super.initState();
    _status = widget.wsService.status;
    _msgSub = widget.wsService.messageStream.listen(_onMessage);
    _statusSub = widget.wsService.statusStream.listen((s) {
      setState(() => _status = s);
      if (s == ConnectionStatus.disconnected) {
        widget.onDisconnect();
      }
    });
  }

  void _onMessage(ServerMessage msg) {
    if (msg.type == 'clipboard_sync') {
      setState(() => _pcClipboard = msg.clipboardText);
    }
  }

  void _send(String jsonMessage) {
    widget.wsService.send(
      RemoDeckMessage._(jsonDecode(jsonMessage) as Map<String, dynamic>),
    );
  }

  // We need a raw send that takes the JSON string
  void _sendRaw(String jsonMessage) {
    widget.wsService._channel?.sink.add(jsonMessage);
  }

  @override
  void dispose() {
    _msgSub.cancel();
    _statusSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPro = widget.proService.isPro;

    final tabs = <Widget>[
      Trackpad(onMessage: _sendRaw),
      KeyboardPanel(onMessage: _sendRaw, isPro: isPro),
      if (isPro) MediaPanel(onMessage: _sendRaw),
      ClipboardPanel(onMessage: _sendRaw, lastReceivedText: _pcClipboard),
    ];

    final tabLabels = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(
        icon: Icon(Icons.touch_app),
        label: 'Trackpad',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.keyboard),
        label: 'Keyboard',
      ),
      if (isPro)
        const BottomNavigationBarItem(
          icon: Icon(Icons.music_note),
          label: 'Media',
        ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.content_paste),
        label: 'Clipboard',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('RemoDeck'),
        centerTitle: true,
        actions: [
          ConnectionIndicator(status: _status),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.pushNamed(context, '/settings');
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _currentTab,
        children: tabs,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentTab,
        onTap: (i) => setState(() => _currentTab = i),
        type: BottomNavigationBarType.fixed,
        items: tabLabels,
      ),
    );
  }
}
```

Note: The home screen above references private members of WebSocketService. We need to adjust the approach — instead, HomeScreen should use the public `send()` method. Let me fix:

Actually, the `send()` method takes an `RemoDeckMessage`, but the widgets emit raw JSON strings via `onMessage`. We should change the approach: widgets emit `RemoDeckMessage` objects instead. But that would change the widget API. Simpler fix: add a `sendRaw(String)` method to WebSocketService.

- [ ] **Step 4: Add sendRaw to WebSocketService**

Add this method to `remodeck-app/lib/services/websocket_service.dart` inside the `WebSocketService` class:

```dart
void sendRaw(String json) {
  _channel?.sink.add(json);
}
```

Then update `HomeScreen._sendRaw` to use `widget.wsService.sendRaw(jsonMessage)` and remove the private member access.

- [ ] **Step 5: Implement settings screen**

Write `remodeck-app/lib/screens/settings_screen.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';

class SettingsScreen extends StatefulWidget {
  final SettingsStore settingsStore;
  final ProService proService;

  const SettingsScreen({
    super.key,
    required this.settingsStore,
    required this.proService,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late double _sensitivity;
  late bool _acceleration;
  late bool _darkMode;

  @override
  void initState() {
    super.initState();
    _sensitivity = widget.settingsStore.sensitivity;
    _acceleration = widget.settingsStore.acceleration;
    _darkMode = widget.settingsStore.darkMode;
  }

  @override
  Widget build(BuildContext context) {
    final isPro = widget.proService.isPro;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const ListTile(
            title: Text('Mouse', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            title: const Text('Sensitivity'),
            subtitle: Slider(
              value: _sensitivity,
              min: 0.5,
              max: 3.0,
              divisions: 10,
              label: _sensitivity.toStringAsFixed(1),
              onChanged: isPro
                  ? (v) {
                      setState(() => _sensitivity = v);
                      widget.settingsStore.setSensitivity(v);
                    }
                  : null,
            ),
            trailing: isPro ? null : const Icon(Icons.lock, size: 16),
          ),
          SwitchListTile(
            title: const Text('Acceleration'),
            value: _acceleration,
            onChanged: isPro
                ? (v) {
                    setState(() => _acceleration = v);
                    widget.settingsStore.setAcceleration(v);
                  }
                : null,
            secondary: isPro ? null : const Icon(Icons.lock, size: 16),
          ),
          const Divider(),
          const ListTile(
            title:
                Text('Appearance', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          SwitchListTile(
            title: const Text('Dark Mode'),
            value: _darkMode,
            onChanged: isPro
                ? (v) {
                    setState(() => _darkMode = v);
                    widget.settingsStore.setDarkMode(v);
                  }
                : null,
            secondary: isPro ? null : const Icon(Icons.lock, size: 16),
          ),
          if (!isPro) ...[
            const Divider(),
            ListTile(
              title: const Text('Upgrade to Pro'),
              subtitle: const Text(
                  'Unlock media control, custom settings, dark mode, and more'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                // TODO: In-app purchase flow (Task 22)
              },
            ),
          ],
          const Divider(),
          const ListTile(
            title: Text('About', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          const ListTile(
            title: Text('RemoDeck'),
            subtitle: Text('Version 0.1.0'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 6: Implement app.dart and main.dart**

Write `remodeck-app/lib/app.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/services/websocket_service.dart';
import 'package:remodeck/services/connection_store.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/home_screen.dart';
import 'package:remodeck/screens/settings_screen.dart';

class RemoDeckApp extends StatefulWidget {
  final SharedPreferences prefs;

  const RemoDeckApp({super.key, required this.prefs});

  @override
  State<RemoDeckApp> createState() => _RemoDeckAppState();
}

class _RemoDeckAppState extends State<RemoDeckApp> {
  late final WebSocketService _wsService;
  late final ConnectionStore _connectionStore;
  late final SettingsStore _settingsStore;
  late final ProService _proService;
  bool _isConnected = false;

  @override
  void initState() {
    super.initState();
    _wsService = WebSocketService();
    _connectionStore = ConnectionStore(widget.prefs);
    _settingsStore = SettingsStore(widget.prefs);
    _proService = ProService(widget.prefs);
  }

  Future<void> _onConnect(String url) async {
    await _wsService.connect(url);
    await _connectionStore.saveConnection(url);

    // Wait for auth_required, then show PIN dialog
    _wsService.messageStream.listen((msg) {
      if (msg.type == 'auth_required' && mounted) {
        _showPinDialog();
      }
      if (msg.type == 'connected' && mounted) {
        setState(() => _isConnected = true);
      }
      if (msg.type == 'error' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg.error ?? 'Connection error')),
        );
      }
    });
  }

  Future<void> _showPinDialog() async {
    final pin = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PinDialog(),
    );
    if (pin != null && pin.length == 4) {
      _wsService.authenticate(pin);
    }
  }

  @override
  void dispose() {
    _wsService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RemoDeck',
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      themeMode: _settingsStore.darkMode ? ThemeMode.dark : ThemeMode.light,
      home: _isConnected
          ? HomeScreen(
              wsService: _wsService,
              proService: _proService,
              onDisconnect: () => setState(() => _isConnected = false),
            )
          : ConnectScreen(
              onConnect: _onConnect,
              history: _proService.isPro ? _connectionStore.history : [],
            ),
      routes: {
        '/settings': (_) => SettingsScreen(
              settingsStore: _settingsStore,
              proService: _proService,
            ),
      },
    );
  }
}
```

Replace `remodeck-app/lib/main.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(RemoDeckApp(prefs: prefs));
}
```

- [ ] **Step 7: Run flutter analyze**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter analyze`
Expected: No errors (warnings OK)

- [ ] **Step 8: Run all Flutter tests**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter test`
Expected: All tests passed

- [ ] **Step 9: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/lib/
git commit -m "feat(app): add screens (connect, home, settings) and app shell"
```

---

## Phase 6: Integration & Polish (Tasks 21-24)

### Task 21: Fix HomeScreen to Use Public API

The HomeScreen currently has a dependency issue. Fix it to use proper public APIs.

**Files:**
- Modify: `remodeck-app/lib/screens/home_screen.dart`

- [ ] **Step 1: Update HomeScreen to use sendRaw**

Replace all `_sendRaw` usages in `home_screen.dart` with `widget.wsService.sendRaw`. Remove the `_send` and `_sendRaw` helper methods. Import `dart:convert` is no longer needed.

The `_sendRaw` method becomes:
```dart
void _sendRaw(String jsonMessage) {
  widget.wsService.sendRaw(jsonMessage);
}
```

- [ ] **Step 2: Run flutter analyze and tests**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-app && flutter analyze && flutter test`
Expected: No errors, all tests pass

- [ ] **Step 3: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/
git commit -m "fix(app): use public WebSocketService API in HomeScreen"
```

---

### Task 22: Ad Integration (google_mobile_ads)

**Files:**
- Modify: `remodeck-app/lib/screens/home_screen.dart`

- [ ] **Step 1: Add banner ad to home screen**

Add to `HomeScreen` build method, between the `AppBar` and the `IndexedStack` body, a banner ad widget for non-Pro users:

```dart
// Inside build(), wrap body in Column:
body: Column(
  children: [
    Expanded(
      child: IndexedStack(
        index: _currentTab,
        children: tabs,
      ),
    ),
    if (!isPro && _currentTab != 0) // hide during trackpad use
      const SizedBox(
        height: 50,
        child: Center(child: Text('Ad placeholder')),
        // Replace with actual AdWidget after AdMob setup:
        // AdWidget(ad: _bannerAd)
      ),
  ],
),
```

Note: Actual AdMob integration requires an AdMob account and app ID. This step adds the placement and logic. The actual ad SDK initialization is done after registering with AdMob.

- [ ] **Step 2: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-app/
git commit -m "feat(app): add ad placement for free tier (trackpad-safe)"
```

---

### Task 23: End-to-End Integration Test

**Files:**
- Create: `remodeck-server/tests/test_e2e.py`

- [ ] **Step 1: Write E2E test for server**

Write `remodeck-server/tests/test_e2e.py`:
```python
"""End-to-end test: connect, authenticate, send commands."""
import asyncio
import json
import pytest
import websockets
from remodeck.server import RemoDeckServer
from remodeck.config import Config


@pytest.fixture
def config():
    return Config(port=28765, heartbeat_interval=1, heartbeat_timeout=1)


@pytest.mark.asyncio
async def test_full_session(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)
    pin = server.get_current_pin()

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        # Auth flow
        msg = json.loads(await ws.recv())
        assert msg["type"] == "auth_required"

        await ws.send(json.dumps({"type": "auth", "pin": pin}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "connected"

        # Send ping
        await ws.send(json.dumps({"type": "ping"}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "pong"

        # Send clipboard
        await ws.send(json.dumps({"type": "clipboard_sync", "text": "test"}))
        # No response expected for clipboard, just verify no error

        # Send mouse move (would move cursor on real system)
        await ws.send(json.dumps({"type": "mouse_move", "dx": 0, "dy": 0}))

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass
```

- [ ] **Step 2: Run E2E test**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/test_e2e.py -v`
Expected: All tests passed

- [ ] **Step 3: Run full server test suite**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && python -m pytest tests/ -v`
Expected: All tests passed

- [ ] **Step 4: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/tests/test_e2e.py
git commit -m "test(server): add end-to-end integration test"
```

---

### Task 24: PyInstaller Packaging

**Files:**
- Create: `remodeck-server/build.sh`

- [ ] **Step 1: Add PyInstaller to requirements**

Add to `remodeck-server/requirements.txt`:
```
pyinstaller>=6.0
```

- [ ] **Step 2: Create build script**

Write `remodeck-server/build.sh`:
```bash
#!/bin/bash
set -e

echo "Building RemoDeck Server..."

pip install -r requirements.txt

pyinstaller \
  --onefile \
  --name remodeck-server \
  --add-data "remodeck:remodeck" \
  main.py

echo ""
echo "Build complete: dist/remodeck-server"
echo "Run with: ./dist/remodeck-server"
```

```bash
chmod +x /Users/kugeraihikaru/アプリ/app5/remodeck-server/build.sh
```

- [ ] **Step 3: Test build (optional — takes time)**

Run: `cd /Users/kugeraihikaru/アプリ/app5/remodeck-server && bash build.sh`
Expected: `dist/remodeck-server` binary is created

- [ ] **Step 4: Commit**

```bash
cd /Users/kugeraihikaru/アプリ/app5
git add remodeck-server/build.sh remodeck-server/requirements.txt
git commit -m "feat(server): add PyInstaller build script for single binary distribution"
```

---

## Summary

| Phase | Tasks | Description |
|---|---|---|
| 1 | 1-4 | Server core: config, discovery, auth, dispatcher |
| 2 | 5-8 | Server handlers: mouse, keyboard, media, clipboard |
| 3 | 9-10 | Server integration: WebSocket server, main entry |
| 4 | 11-14 | Flutter core: project, message model, WS service, stores |
| 5 | 15-20 | Flutter UI: trackpad, keyboard, media, clipboard, screens |
| 6 | 21-24 | Integration: fixes, ads, E2E test, packaging |

**Total: 24 tasks**
