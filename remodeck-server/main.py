#!/usr/bin/env python3
"""RemoDeck Server - Remote control your PC from your phone."""
import argparse
import asyncio
import logging
import sys
import threading

from remodeck.config import Config
from remodeck.discovery import get_local_ip, build_ws_url, generate_qr_text
from remodeck.server import RemoDeckServer


def run_headless():
    """Original CLI mode."""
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


def run_gui():
    """GUI mode with Tkinter window + system tray."""
    from gui.app import RemoDeckWindow
    from gui.tray import TrayIcon
    from gui import autostart

    # Suppress noisy websocket handshake errors from port scanners
    logging.getLogger("websockets").setLevel(logging.CRITICAL)

    config = Config()
    ip = get_local_ip()
    url = build_ws_url(ip, config.port)

    window = None

    def on_status_change(event: str, data: dict):
        """Called from server thread — schedule UI update on main thread."""
        if window is None:
            return
        if event == "client_connected":
            window.root.after(0, lambda: window.update_status(
                "connected", data.get("hostname", "")))
        elif event == "client_disconnected":
            window.root.after(0, lambda: window.update_status("waiting"))
            new_pin = server.get_current_pin()
            if new_pin:
                window.root.after(0, lambda p=new_pin: window.update_pin(p))
        elif event == "pin_changed":
            new_pin = data.get("pin", "")
            window.root.after(0, lambda p=new_pin: window.update_pin(p))

    server = RemoDeckServer(config, on_status_change=on_status_change)
    pin = server.get_current_pin()

    def start_server_thread():
        loop = asyncio.new_event_loop()
        asyncio.set_event_loop(loop)
        loop.run_until_complete(server.start())

    server_thread = threading.Thread(target=start_server_thread, daemon=True)
    server_thread.start()

    def on_new_pin():
        server.regenerate_pin()

    def on_disconnect():
        server.disconnect_all()

    def on_quit():
        server.stop()
        tray.stop()

    def on_quit_and_close():
        on_quit()
        window.root.destroy()

    def on_show():
        window.root.after(0, window.show)

    window = RemoDeckWindow(
        ws_url=url,
        pin=pin,
        on_new_pin=on_new_pin,
        on_disconnect=on_disconnect,
        on_quit=on_quit,
    )

    # Wire autostart checkbox
    def on_autostart_toggle():
        if window._autostart_var.get():
            autostart.enable()
        else:
            autostart.disable()

    window._autostart_check.configure(command=on_autostart_toggle)
    window.set_autostart_state(autostart.is_enabled())

    # Start system tray
    tray = TrayIcon(on_show=on_show, on_quit=lambda: window.root.after(0, on_quit_and_close))
    tray.start()

    # On macOS, tray is not available — close window = quit app
    if not tray.is_available:
        window.root.protocol("WM_DELETE_WINDOW", on_quit_and_close)

    logging.info(f"RemoDeck GUI started — {url}")
    window.run()


def main():
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

    parser = argparse.ArgumentParser(description="RemoDeck Server")
    parser.add_argument("--headless", action="store_true",
                        help="Run in headless (CLI) mode without GUI")
    args = parser.parse_args()

    if args.headless:
        run_headless()
    else:
        run_gui()


if __name__ == "__main__":
    main()
