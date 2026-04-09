#!/bin/bash
set -e
echo "Building RemoDeck Server..."

if [ ! -d ".venv" ]; then
    python3 -m venv .venv
fi

.venv/bin/pip install -r requirements.txt
.venv/bin/pip install pyinstaller

# GUI build (default) — windowed app with tray support
.venv/bin/pyinstaller \
  --onefile \
  --windowed \
  --name remodeck-server \
  --hidden-import pystray._darwin \
  --hidden-import pystray._win32 \
  --hidden-import pystray._xorg \
  --add-data "gui:gui" \
  main.py

echo ""
echo "Build complete: dist/remodeck-server"
echo "Run with: ./dist/remodeck-server"
echo "Run headless: ./dist/remodeck-server --headless"
