#!/bin/bash
# Installs the latest MacStack without the Gatekeeper warning.
# curl does not mark downloads as quarantined, so macOS does not ask to verify the app.
#   curl -fsSL https://raw.githubusercontent.com/merletlouis1-png/MacStack/main/install.sh | bash
# Env: MACSTACK_DIR (install folder, default /Applications), MACSTACK_NO_OPEN=1 (do not launch).
set -euo pipefail

DEST="${MACSTACK_DIR:-/Applications}"
URL="https://github.com/merletlouis1-png/MacStack/releases/latest/download/MacStack.dmg"
TMP="$(mktemp -d)"
MNT="$TMP/mnt"
cleanup() { hdiutil detach "$MNT" -quiet 2>/dev/null || true; rm -R "$TMP" 2>/dev/null || true; }
trap cleanup EXIT

echo "Downloading MacStack..."
curl -fL --progress-bar -o "$TMP/MacStack.dmg" "$URL"

mkdir -p "$MNT" "$DEST"
hdiutil attach "$TMP/MacStack.dmg" -nobrowse -readonly -mountpoint "$MNT" -quiet

if [ -d "$DEST/MacStack.app" ]; then
  pkill -x MacStack 2>/dev/null || true
  rm -R "$DEST/MacStack.app"
fi
ditto "$MNT/MacStack.app" "$DEST/MacStack.app"
# Belt and braces: clear any quarantine flag (a no-op for curl downloads).
xattr -dr com.apple.quarantine "$DEST/MacStack.app" 2>/dev/null || true

echo "Installed: $DEST/MacStack.app"
[ "${MACSTACK_NO_OPEN:-0}" = "1" ] || open "$DEST/MacStack.app"
