#!/bin/zsh
cd -- "${0:A:h}"
PYTHON_BIN="$(command -v python3)"
if [[ -z "$PYTHON_BIN" ]]; then
  echo "Python 3 is required. Install Python from python.org."
  read -r "?Press Return to close."
  exit 1
fi
echo "Open http://localhost:8765 on this Mac."
"$PYTHON_BIN" - <<'PYTHON'
from network import ipad_urls
from urllib.parse import urlsplit
addresses = ipad_urls()
if addresses:
    for url in addresses:
        print("Mac IP address: " + urlsplit(url).hostname, flush=True)
        print("Open in iPad Safari: " + url, flush=True)
    print("Keep the Mac awake and the iPad on the same network.", flush=True)
else:
    print("No local IP address found. Connect this Mac to Wi-Fi or Ethernet and run this command again.", flush=True)
PYTHON
"$PYTHON_BIN" server.py --host 0.0.0.0
read -r "?Press Return to close."
