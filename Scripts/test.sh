#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# The AppKit tests load localizations and artwork from the built app.
if [ ! -d build/Reelflow.app ]; then bash build.sh; fi
for suite in UPDATE LOADER LOCALIZATION LAYOUT MEDIA; do
    binary="build/${suite}_TEST"
    xcrun swiftc -target "$(uname -m)-apple-macosx13.0" -D "${suite}_TEST" \
        Sources/*.swift Tests/*.swift -o "$binary"
    "$binary"
done
