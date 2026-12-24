#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
output="$PWD/build/releases/Reelflow-${version}-universal.dmg"
mkdir -p build/releases
work=$(mktemp -d "$PWD/build/dmg.XXXXXX")
mounted=false
cleanup() {
    if [ "$mounted" = true ]; then hdiutil detach "$work/mount" >/dev/null || return 1; fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$work/staging/.background" "$work/mount"
ditto build/Reelflow.app "$work/staging/Reelflow.app"
ln -s /Applications "$work/staging/Applications"
xcrun swift Scripts/DMGBackground.swift "$work/staging/.background/installer.tiff"
hdiutil create -quiet -volname Reelflow -fs HFS+ -format UDRW -srcfolder "$work/staging" "$work/writable.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$work/mount" "$work/writable.dmg"
mounted=true
osascript - "$work/mount" <<'APPLESCRIPT'
on run argv
    set mountFolder to POSIX file (item 1 of argv) as alias
    tell application "Finder"
        tell folder (mountFolder as text)
            open
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set pathbar visible of container window to false
            set bounds of container window to {200, 150, 860, 490}
            set opts to icon view options of container window
            set arrangement of opts to not arranged
            set icon size of opts to 128
            set text size of opts to 14
            set background picture of opts to file ".background:installer.tiff"
            set position of item "Reelflow.app" to {170, 156}
            set position of item "Applications" to {490, 156}
            update without registering applications
            close container window
        end tell
    end tell
end run
APPLESCRIPT
# Finder saves the window layout asynchronously, even after the window closes.
has_layout() {
    local store="$work/mount/.DS_Store"
    [ -s "$work/mount/.background/installer.tiff" ] &&
        [ -s "$store" ] &&
        LC_ALL=C grep -aFq 'installer.tiff' "$store" &&
        LC_ALL=C grep -aFq 'Iloc' "$store"
}
for ((attempt=0; attempt<60; attempt++)); do
    if has_layout; then break; fi
    sleep 0.5
done
if ! has_layout; then
    echo "Finder did not save the DMG background and icon layout within 30 seconds" >&2
    exit 1
fi
sync
hdiutil detach -quiet "$work/mount"
mounted=false
image="$work/installer.dmg"
hdiutil convert -quiet "$work/writable.dmg" -format UDZO -imagekey zlib-level=9 -o "$image"
hdiutil verify "$image"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$work/mount" "$image"
mounted=true
if ! has_layout; then
    echo "Final DMG is missing the Finder background or icon layout" >&2
    exit 1
fi
hdiutil detach -quiet "$work/mount"
mounted=false
mv "$image" "$output"
(cd build/releases && shasum -a 256 "$(basename "$output")" > "$(basename "$output").sha256")
echo "DMG: $output"
