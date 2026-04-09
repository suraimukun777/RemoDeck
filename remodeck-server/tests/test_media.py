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
