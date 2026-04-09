"""OS-specific auto-start registration for RemoDeck."""

import os
import platform
import sys

try:
    import winreg
except ImportError:
    winreg = None

APP_NAME = "RemoDeck"

_MACOS_PLIST_PATH = os.path.expanduser(
    "~/Library/LaunchAgents/com.remodeck.server.plist"
)
_LINUX_DESKTOP_PATH = os.path.expanduser(
    "~/.config/autostart/remodeck.desktop"
)
_WINDOWS_RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"


def _get_exe_path() -> str:
    """Get path to current executable (works with PyInstaller frozen builds)."""
    if getattr(sys, "frozen", False):
        return sys.executable
    return os.path.abspath(sys.argv[0])


def is_enabled() -> bool:
    """Check if auto-start is currently enabled."""
    system = platform.system()

    if system == "Darwin":
        return os.path.isfile(_MACOS_PLIST_PATH)

    elif system == "Windows":
        if winreg is None:
            return False
        try:
            key = winreg.OpenKey(
                winreg.HKEY_CURRENT_USER,
                _WINDOWS_RUN_KEY,
                0,
                winreg.KEY_READ,
            )
            winreg.QueryValueEx(key, APP_NAME)
            winreg.CloseKey(key)
            return True
        except (OSError, FileNotFoundError):
            return False

    elif system == "Linux":
        return os.path.isfile(_LINUX_DESKTOP_PATH)

    return False


def enable():
    """Register auto-start for the current OS."""
    system = platform.system()
    exe_path = _get_exe_path()

    if system == "Darwin":
        os.makedirs(os.path.dirname(_MACOS_PLIST_PATH), exist_ok=True)
        plist_content = f"""\
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
    "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.remodeck.server</string>
    <key>ProgramArguments</key>
    <array>
        <string>{exe_path}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
"""
        with open(_MACOS_PLIST_PATH, "w", encoding="utf-8") as f:
            f.write(plist_content)

    elif system == "Windows":
        if winreg is None:
            raise RuntimeError("winreg is not available on this platform")
        key = winreg.OpenKey(
            winreg.HKEY_CURRENT_USER,
            _WINDOWS_RUN_KEY,
            0,
            winreg.KEY_SET_VALUE,
        )
        winreg.SetValueEx(key, APP_NAME, 0, winreg.REG_SZ, exe_path)
        winreg.CloseKey(key)

    elif system == "Linux":
        os.makedirs(os.path.dirname(_LINUX_DESKTOP_PATH), exist_ok=True)
        desktop_content = f"""\
[Desktop Entry]
Type=Application
Name={APP_NAME}
Exec={exe_path}
Hidden=false
NoDisplay=false
X-GNOME-Autostart-enabled=true
"""
        with open(_LINUX_DESKTOP_PATH, "w", encoding="utf-8") as f:
            f.write(desktop_content)


def disable():
    """Remove auto-start registration."""
    system = platform.system()

    if system == "Darwin":
        try:
            os.remove(_MACOS_PLIST_PATH)
        except FileNotFoundError:
            pass

    elif system == "Windows":
        if winreg is None:
            return
        try:
            key = winreg.OpenKey(
                winreg.HKEY_CURRENT_USER,
                _WINDOWS_RUN_KEY,
                0,
                winreg.KEY_SET_VALUE,
            )
            winreg.DeleteValue(key, APP_NAME)
            winreg.CloseKey(key)
        except (OSError, FileNotFoundError):
            pass

    elif system == "Linux":
        try:
            os.remove(_LINUX_DESKTOP_PATH)
        except FileNotFoundError:
            pass
