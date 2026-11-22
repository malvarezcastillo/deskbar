#!/bin/bash
# Build, sign with this machine's persistent certificate, replace
# /Applications/DeskBar.app and restart it. Stops at the first failure, so a
# failed build never installs a stale binary.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

bash scripts/setup-signing.sh
swift build -c release
DESKBAR_REQUIRE_SIGNING=1 bash scripts/package.sh

# SIGTERM, never kill -9: DeskBar restores the Dock on the way out.
pkill -x DeskBar || true
while pgrep -xq DeskBar; do sleep 0.2; done
ditto .build/release/DeskBar.app /Applications/DeskBar.app
open /Applications/DeskBar.app
echo "Installed and restarted /Applications/DeskBar.app"
