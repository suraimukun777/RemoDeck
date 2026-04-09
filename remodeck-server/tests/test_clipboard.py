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
