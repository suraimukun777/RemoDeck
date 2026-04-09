# RemoDeck

Smartphone remote control for your PC. Control mouse, keyboard, media, and clipboard from your phone over Wi-Fi.

Unlike Remote Mouse and Unified Remote, RemoDeck has a dark-first industrial premium design built around the trackpad as a primary control surface — not an afterthought.

## Features

- Trackpad with gestures (move, click, scroll, drag)
- Keyboard with special keys, modifiers, and shortcut presets
- Media control (play/pause, volume, track skip)
- Clipboard sync between phone and PC
- QR code + PIN authentication for instant setup
- Dark-first industrial premium design
- Cross-platform: iOS + Android app, macOS + Windows + Linux server

## Quick Start

### PC Server

```bash
cd remodeck-server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/python main.py
```

A QR code and PIN will be displayed in the terminal.

### Mobile App

```bash
cd remodeck-app
flutter pub get
flutter run
```

Scan the QR code or enter the IP address, then enter the PIN.

## Architecture

The Flutter app sends JSON messages over WebSocket (local LAN) to a Python server. The server uses pynput to translate incoming messages into real mouse movements, keystrokes, media key presses, and clipboard reads/writes on the host PC.

```
RemoDeck App (Flutter)  <──WebSocket/LAN──>  RemoDeck Server (Python)
  - Trackpad gestures                          - pynput mouse/keyboard
  - Keyboard input                             - Media key control
  - Media controls                             - pyperclip clipboard
  - Clipboard sync                             - QR code + PIN auth
  iOS / Android                                macOS / Windows / Linux
```

## Project Structure

```
remodeck-server/    # Python WebSocket server
remodeck-app/       # Flutter mobile app
docs/              # Design specs and plans
DESIGN.md          # Design system
CHANGELOG.md       # Version history
```

## Tech Stack

- **Server:** Python 3.11+, pynput, websockets, pyperclip, qrcode
- **App:** Flutter/Dart, web_socket_channel, mobile_scanner, shared_preferences

## Free vs Pro

| Feature | Free | Pro |
|---|---|---|
| Trackpad | Yes | Yes |
| Keyboard | Yes | Yes |
| Clipboard sync | Yes | Yes |
| Media control | - | Yes |
| Custom sensitivity | - | Yes |
| Auto-reconnect | - | Yes |
| Ad-free | - | Yes |

## License

TBD
