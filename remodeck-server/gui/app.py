"""RemoDeck main Tkinter GUI window."""
from __future__ import annotations

import io
import tkinter as tk
from tkinter import ttk
from typing import Callable

import qrcode
from PIL import Image, ImageTk


# Design tokens matching the mobile app
BG = "#0F1117"
SURFACE = "#1A1D27"
PRIMARY = "#3B82F6"
TEXT = "#E2E8F0"
TEXT_MUTED = "#64748B"
BORDER = "#2A2E3B"
GREEN = "#22C55E"
YELLOW = "#F59E0B"
RED = "#EF4444"

FONT_FAMILY = "Helvetica"


def _make_qr_image(url: str, size: int = 180) -> ImageTk.PhotoImage:
    """Generate a QR code image for the given URL."""
    qr = qrcode.QRCode(
        version=1,
        error_correction=qrcode.constants.ERROR_CORRECT_M,
        box_size=4,
        border=2,
    )
    qr.add_data(url)
    qr.make(fit=True)
    img = qr.make_image(fill_color="#0F1117", back_color="#E2E8F0")
    img = img.resize((size, size), Image.LANCZOS)
    return ImageTk.PhotoImage(img)


class RemoDeckWindow:
    """Main GUI window for the RemoDeck server."""

    def __init__(
        self,
        ws_url: str,
        pin: str,
        on_new_pin: Callable[[], None],
        on_disconnect: Callable[[], None],
        on_quit: Callable[[], None],
    ):
        self._ws_url = ws_url
        self._on_new_pin = on_new_pin
        self._on_disconnect = on_disconnect
        self._on_quit = on_quit

        self.root = tk.Tk()
        self.root.title("RemoDeck")
        self.root.geometry("300x620")
        self.root.resizable(False, False)
        self.root.configure(bg=BG)

        # Set window icon
        try:
            import os
            icon_path = os.path.join(os.path.dirname(__file__), "icon.png")
            if os.path.exists(icon_path):
                icon_img = Image.open(icon_path).resize((64, 64), Image.LANCZOS)
                self._window_icon = ImageTk.PhotoImage(icon_img)
                self.root.iconphoto(True, self._window_icon)
        except Exception:
            pass

        # Hide on close instead of quitting
        self.root.protocol("WM_DELETE_WINDOW", self.root.withdraw)

        self._build_ui(pin)
        self.update_status("waiting")

    # ------------------------------------------------------------------
    # UI construction
    # ------------------------------------------------------------------

    def _card(self, parent: tk.Widget, pady: tuple[int, int] = (0, 8)) -> tk.Frame:
        """Return a styled card frame."""
        frame = tk.Frame(
            parent,
            bg=SURFACE,
            highlightbackground=BORDER,
            highlightthickness=1,
        )
        frame.pack(fill="x", padx=16, pady=pady)
        return frame

    def _build_ui(self, pin: str) -> None:
        # ── Header ──────────────────────────────────────────────
        header = tk.Frame(self.root, bg=BG)
        header.pack(fill="x", padx=16, pady=(20, 12))

        tk.Label(
            header,
            text="RemoDeck",
            font=(FONT_FAMILY, 20, "bold"),
            fg=PRIMARY,
            bg=BG,
        ).pack()

        tk.Label(
            header,
            text="v0.1.0",
            font=(FONT_FAMILY, 10),
            fg=TEXT_MUTED,
            bg=BG,
        ).pack()

        # ── QR Code card ─────────────────────────────────────────
        qr_card = self._card(self.root, pady=(0, 8))
        qr_card.pack_configure(pady=(0, 8))

        self._qr_photo = _make_qr_image(self._ws_url, size=180)
        self._qr_label = tk.Label(
            qr_card,
            image=self._qr_photo,
            bg=SURFACE,
            cursor="hand2",
        )
        self._qr_label.pack(pady=12)

        tk.Label(
            qr_card,
            text=self._ws_url,
            font=(FONT_FAMILY, 8),
            fg=TEXT_MUTED,
            bg=SURFACE,
            wraplength=260,
        ).pack(pady=(0, 10))

        # ── PIN card ─────────────────────────────────────────────
        pin_card = self._card(self.root, pady=(0, 8))

        tk.Label(
            pin_card,
            text="PIN",
            font=(FONT_FAMILY, 10),
            fg=TEXT_MUTED,
            bg=SURFACE,
        ).pack(pady=(10, 2))

        self._pin_label = tk.Label(
            pin_card,
            text=self._format_pin(pin),
            font=(FONT_FAMILY, 28, "bold"),
            fg=TEXT,
            bg=SURFACE,
        )
        self._pin_label.pack(pady=(0, 10))

        # ── Status card ──────────────────────────────────────────
        status_card = self._card(self.root, pady=(0, 8))

        status_row = tk.Frame(status_card, bg=SURFACE)
        status_row.pack(pady=10, padx=12, fill="x")

        self._dot = tk.Label(
            status_row,
            text="●",
            font=(FONT_FAMILY, 12),
            fg=YELLOW,
            bg=SURFACE,
        )
        self._dot.pack(side="left", padx=(0, 6))

        self._status_label = tk.Label(
            status_row,
            text="Waiting for connection…",
            font=(FONT_FAMILY, 11),
            fg=TEXT,
            bg=SURFACE,
        )
        self._status_label.pack(side="left")

        self._detail_label = tk.Label(
            status_card,
            text="",
            font=(FONT_FAMILY, 9),
            fg=TEXT_MUTED,
            bg=SURFACE,
        )
        self._detail_label.pack(pady=(0, 8), padx=12)

        # ── Buttons ──────────────────────────────────────────────
        btn_frame = tk.Frame(self.root, bg=BG)
        btn_frame.pack(fill="x", padx=16, pady=(0, 8))

        # -- New PIN button --
        new_pin_frame = tk.Frame(btn_frame, bg=PRIMARY, cursor="hand2")
        new_pin_frame.pack(side="left", fill="x", expand=True, padx=(0, 6))
        self._new_pin_label = tk.Label(
            new_pin_frame, text="New PIN",
            font=(FONT_FAMILY, 13, "bold"), fg="#FFFFFF", bg=PRIMARY,
            padx=12, pady=12, cursor="hand2",
        )
        self._new_pin_label.pack(fill="x")
        self._new_pin_frame = new_pin_frame

        def _new_pin_hover_enter(e):
            new_pin_frame.config(bg="#2563EB")
            self._new_pin_label.config(bg="#2563EB")

        def _new_pin_hover_leave(e):
            new_pin_frame.config(bg=PRIMARY)
            self._new_pin_label.config(bg=PRIMARY)

        def _new_pin_click(e):
            new_pin_frame.config(bg="#1D4ED8")
            self._new_pin_label.config(bg="#1D4ED8")
            self.root.after(100, lambda: (
                new_pin_frame.config(bg=PRIMARY),
                self._new_pin_label.config(bg=PRIMARY),
            ))
            self._on_new_pin()

        for w in (new_pin_frame, self._new_pin_label):
            w.bind("<Enter>", _new_pin_hover_enter)
            w.bind("<Leave>", _new_pin_hover_leave)
            w.bind("<Button-1>", _new_pin_click)

        # -- Disconnect button --
        disconnect_frame = tk.Frame(btn_frame, bg=BORDER, cursor="hand2")
        disconnect_frame.pack(side="left", fill="x", expand=True, padx=(6, 0))
        self._disconnect_label = tk.Label(
            disconnect_frame, text="Disconnect",
            font=(FONT_FAMILY, 13, "bold"), fg=TEXT_MUTED, bg=BORDER,
            padx=12, pady=12, cursor="hand2",
        )
        self._disconnect_label.pack(fill="x")
        self._disconnect_frame = disconnect_frame
        self._disconnect_enabled = False

        def _disc_hover_enter(e):
            if self._disconnect_enabled:
                disconnect_frame.config(bg=SURFACE)
                self._disconnect_label.config(bg=SURFACE)

        def _disc_hover_leave(e):
            if self._disconnect_enabled:
                disconnect_frame.config(bg=BORDER)
                self._disconnect_label.config(bg=BORDER)

        def _disc_click(e):
            if self._disconnect_enabled:
                disconnect_frame.config(bg="#1A1D27")
                self._disconnect_label.config(bg="#1A1D27")
                self.root.after(100, lambda: (
                    disconnect_frame.config(bg=BORDER),
                    self._disconnect_label.config(bg=BORDER),
                ))
                self._on_disconnect()

        for w in (disconnect_frame, self._disconnect_label):
            w.bind("<Enter>", _disc_hover_enter)
            w.bind("<Leave>", _disc_hover_leave)
            w.bind("<Button-1>", _disc_click)

        # ── Autostart checkbox ───────────────────────────────────
        bottom = tk.Frame(self.root, bg=BG)
        bottom.pack(fill="x", padx=16, pady=(0, 16))

        self._autostart_var = tk.BooleanVar(value=False)
        self._autostart_check = tk.Checkbutton(
            bottom,
            text="ログイン時に自動起動",
            variable=self._autostart_var,
            font=(FONT_FAMILY, 10),
            fg=TEXT_MUTED,
            bg=BG,
            activebackground=BG,
            activeforeground=TEXT,
            selectcolor=SURFACE,
            relief="flat",
            bd=0,
            cursor="hand2",
        )
        self._autostart_check.pack(side="left")

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    def update_pin(self, pin: str) -> None:
        """Update the PIN display."""
        self._pin_label.config(text=self._format_pin(pin))

    def update_status(self, status: str, detail: str = "") -> None:
        """Update status dot and label.

        status: "waiting" | "connected" | "error"
        """
        if status == "connected":
            dot_color = GREEN
            status_text = "Connected"
            self._disconnect_enabled = True
            self._disconnect_label.config(fg=TEXT, cursor="hand2")
            self._disconnect_frame.config(cursor="hand2")
        elif status == "error":
            dot_color = RED
            status_text = "Error"
            self._disconnect_enabled = False
            self._disconnect_label.config(fg=TEXT_MUTED, cursor="")
            self._disconnect_frame.config(cursor="")
        else:  # waiting
            dot_color = YELLOW
            status_text = "Waiting for connection…"
            self._disconnect_enabled = False
            self._disconnect_label.config(fg=TEXT_MUTED, cursor="")
            self._disconnect_frame.config(cursor="")

        self._dot.config(fg=dot_color)
        self._status_label.config(text=status_text)
        self._detail_label.config(text=detail)

    def set_autostart_state(self, enabled: bool) -> None:
        """Set the autostart checkbox state."""
        self._autostart_var.set(enabled)

    def show(self) -> None:
        """Show and raise the window."""
        self.root.deiconify()
        self.root.lift()
        self.root.focus_force()

    def run(self) -> None:
        """Start the Tkinter main loop."""
        self.root.mainloop()
        self._on_quit()

    # ------------------------------------------------------------------
    # Helpers
    # ------------------------------------------------------------------

    @staticmethod
    def _format_pin(pin: str) -> str:
        """Format a 4-digit PIN with spacing: '1234' → '1  2  3  4'."""
        return "  ".join(list(pin))
