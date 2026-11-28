#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="build/Reelflow.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
case "${1:-native}" in
    native) architectures=("$(uname -m)") ;;
    universal) architectures=(arm64 x86_64) ;;
    *) echo "Usage: bash build.sh [native|universal]" >&2; exit 1 ;;
esac
binaries=()
for arch in "${architectures[@]}"; do
    binary="build/Reelflow-$arch"
    xcrun swiftc -O -target "$arch-apple-macosx13.0" Sources/*.swift -o "$binary"
    binaries+=("$binary")
done
if [ "${#binaries[@]}" -eq 1 ]; then
    cp "${binaries[0]}" "$APP/Contents/MacOS/Reelflow"
else
    xcrun lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/Reelflow"
fi
cp Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
echo "Built: $PWD/$APP"
