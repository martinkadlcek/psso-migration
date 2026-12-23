#!/bin/bash
# Builds the app and opens it in demo mode, which never changes the Mac.
# Usage: scripts/run-demo.sh [config.plist]   (default: examples/demo-config.plist)
set -euo pipefail
config="${1:-$(dirname "$0")/../examples/demo-config.plist}"
config="$(cd "$(dirname "$config")" && pwd)/$(basename "$config")"
cd "$(dirname "$0")/.."
xcodebuild -project "pSSO Migration.xcodeproj" -scheme "pSSO Migration" -configuration Debug \
    -derivedDataPath build CODE_SIGN_IDENTITY=- build -quiet
exec "build/Build/Products/Debug/pSSO Migration.app/Contents/MacOS/pSSO Migration" --demo --config "$config"
