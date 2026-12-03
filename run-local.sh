#!/bin/bash
set -euo pipefail

# Canonical single AWS EC2 production URL (local localhost:8080/DB launcher commented out below).
EC2_URL="https://novtekatk.51.20.4.247.nip.io"
echo "Opening canonical AWS EC2 application: $EC2_URL"
open "$EC2_URL" || true

# --- Legacy local Express + localhost:8080 runner (disabled to keep single AWS EC2 URL) ---
# cd "$(dirname "$0")/backend/express_server"
# node server.js &
# cd ../../app && flutter run -d chrome --web-port=5000
