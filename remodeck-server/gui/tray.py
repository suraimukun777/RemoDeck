"""RemoDeck system tray icon using pystray."""
from __future__ import annotations

import logging
import platform
import threading
from typing import Callable

from PIL import Image, ImageDraw

logger = logging.getLogger(__name__)


def _create_icon_image() -> Image.Image:
    """Return a 64x64 PIL Image: blue circle with white 'A' in the center."""
    size = 64
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # Blue (#3B82F6) filled circle
    margin = 2
    draw.ellipse(
        [margin, margin, size - margin - 1, size - margin - 1],
        fill="#3B82F6",
    )

    # White "A" centered — use the default bitmap font (always available)
    text = "A"
    bbox = draw.textbbox((0, 0), text)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    x = (size - text_w) // 2 - bbox[0]
    y = (size - text_h) // 2 - bbox[1]
    draw.text((x, y), text, fill="white")

    return img


class TrayIcon:
    """System tray icon for RemoDeck.

    On macOS, pystray requires the main thread (AppKit), which conflicts
    with Tkinter. We attempt to start in a background thread and gracefully
    degrade if it fails.
    """

    def __init__(self, on_show: Callable[[], None], on_quit: Callable[[], None]) -> None:
        self._on_show = on_show
        self._on_quit = on_quit
        self._icon = None
        self._available = False

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    def start(self) -> None:
        """Start the tray icon in a background daemon thread."""
        try:
            import pystray
        except ImportError:
            logger.warning("pystray not available — skipping system tray")
            return

        if platform.system() == "Darwin":
            # macOS: pystray needs the main thread (AppKit), but Tkinter
            # already owns it. Skip tray on macOS to avoid GIL crash.
            logger.info("System tray not available on macOS (AppKit conflict)")
            return

        menu = pystray.Menu(
            pystray.MenuItem(
                "Open RemoDeck",
                self._handle_show,
                default=True,
            ),
            pystray.Menu.SEPARATOR,
            pystray.MenuItem("Quit", self._handle_quit),
        )

        self._icon = pystray.Icon(
            name="RemoDeck",
            icon=_create_icon_image(),
            title="RemoDeck",
            menu=menu,
        )

        thread = threading.Thread(target=self._run_icon, daemon=True)
        thread.start()

    def stop(self) -> None:
        """Stop the tray icon."""
        if self._icon is not None and self._available:
            try:
                self._icon.stop()
            except Exception:
                pass
            self._icon = None
            self._available = False

    @property
    def is_available(self) -> bool:
        return self._available

    # ------------------------------------------------------------------
    # Internal
    # ------------------------------------------------------------------

    def _run_icon(self) -> None:
        try:
            self._available = True
            self._icon.run()
        except Exception as e:
            logger.warning(f"System tray failed: {e}")
            self._available = False

    def _handle_show(self, icon, item) -> None:
        self._on_show()

    def _handle_quit(self, icon, item) -> None:
        self._on_quit()
