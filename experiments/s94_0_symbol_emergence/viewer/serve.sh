#!/bin/sh
# Local read-only viewer server (enables microphone Web Audio getUserMedia on http://localhost:8765)
cd "$(dirname "$0")" || exit 1
echo "Serving S94-0 Synesthetic Viewer at http://localhost:8765/"
exec python3 -m http.server 8765 --bind 127.0.0.1
