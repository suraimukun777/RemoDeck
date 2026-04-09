# RemoDeck Changelog

## v0.1.0 (2026-04-05)

Initial implementation of RemoDeck remote control app.

### Server (Python)
- Project setup with Config dataclass
- Discovery module (IP detection + QR code generation)
- PIN authentication with brute-force protection (secrets module)
- Message dispatcher with type routing
- Mouse handler with client-side sensitivity
- Keyboard handler with special keys + combos
- Media handler (play/pause, volume, track control)
- Clipboard handler with poll detection
- WebSocket server with auth flow and clipboard sync
- Main entry point with QR code display
- PyInstaller build script
- E2E integration test

### App (Flutter)
- Message model with JSON serialization
- WebSocket service with reconnection and heartbeat
- Connection store, settings store, and pro service
- Trackpad widget with gestures, click buttons, landscape support
- Keyboard panel with special keys, modifiers, shortcuts
- Media panel with playback and volume controls
- Clipboard panel and service for PC<->phone sync
- Connection indicator widget
- Connect screen (QR scan + manual entry + PIN dialog)
- Home screen with tab navigation
- Settings screen with Pro/Free gating
- Dark theme (DESIGN.md colors applied)
- Haptic feedback on controls
- Auth failure handling (no infinite loop)
- Android INTERNET permission, iOS camera permission

### Design
- DESIGN.md with Industrial/Premium dark-first aesthetic
- Competitive analysis of 6 apps (Remote Mouse, Unified Remote, WiFi Mouse, KDE Connect, BT K&M, Mobile Mouse)
- Design preview HTML page
