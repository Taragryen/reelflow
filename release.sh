#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh universal
APP="build/Reelflow.app"
codesign --verify --deep --strict "$APP"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
archive="Reelflow-${version}-universal.zip"
mkdir -p build/releases
ditto -c -k --sequesterRsrc --keepParent "$APP" "build/releases/$archive"
(cd build/releases && shasum -a 256 "$archive" > "$archive.sha256")
echo "Release: $PWD/build/releases/$archive"

bash Scripts/create-dmg.sh
