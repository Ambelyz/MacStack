#!/bin/bash
# Builds a themed DMG: dark background, arrow, MacStack icon and Applications shortcut.
# Usage: release/make-dmg.sh /path/to/MacStack.app MacStack-1.3.0.dmg
set -euo pipefail
APP="$1"; OUT="$2"; HERE="$(cd "$(dirname "$0")" && pwd)"; TMP="$(mktemp -d)"; V=/Volumes/MacStack
hdiutil detach "$V" -quiet 2>/dev/null || true
hdiutil create -size 40m -fs HFS+ -volname MacStack -type UDIF -ov "$TMP/rw.dmg" >/dev/null
hdiutil attach "$TMP/rw.dmg" -noautoopen -mountpoint "$V" >/dev/null
ditto "$APP" "$V/MacStack.app"; ln -s /Applications "$V/Applications"
mkdir "$V/.background"; cp "$HERE/dmg-background.tiff" "$V/.background/background.tiff"
cp "$HERE/VolumeIcon.icns" "$V/.VolumeIcon.icns"; SetFile -a C "$V"
osascript <<'OSA'
tell application "Finder"
  tell disk "MacStack"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 542}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "MacStack.app" of container window to {165, 190}
    set position of item "Applications" of container window to {495, 190}
    update without registering applications
    delay 2
    close
  end tell
end tell
OSA
sleep 2; sync; hdiutil detach "$V" -quiet
rm -f "$OUT"; hdiutil convert "$TMP/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
echo "Wrote $OUT"
