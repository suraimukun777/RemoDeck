from unittest.mock import MagicMock, patch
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
    # Server no longer applies sensitivity; raw dx/dy are passed through
    # regardless of the config value (sensitivity is client-side only).
    mock_mouse = MagicMock()
    mock_mouse_cls.return_value = mock_mouse
    handler = MouseHandler(Config(mouse_sensitivity=2.0))
    handler.handle({"type": "mouse_move", "dx": 10.0, "dy": 5.0})
    mock_mouse.move.assert_called_once_with(10.0, 5.0)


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
