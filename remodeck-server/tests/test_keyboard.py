from unittest.mock import MagicMock, patch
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
