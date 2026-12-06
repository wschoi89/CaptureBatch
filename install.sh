#!/bin/bash
# Install or update CaptureBatch from the latest GitHub release.
#
#   curl -fsSL https://raw.githubusercontent.com/wschoi89/CaptureBatch/main/install.sh | bash
#
# Files downloaded with curl are not quarantined, so macOS does not show the
# "unidentified developer" dialog for this install. Read this script before running it.
set -euo pipefail

REPO="${CAPTUREBATCH_REPO:-wschoi89/CaptureBatch}"
URL="https://github.com/$REPO/releases/latest/download/CaptureBatch.zip"

DEST=/Applications
if [ ! -w "$DEST" ]; then DEST="$HOME/Applications"; mkdir -p "$DEST"; fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "Downloading $URL"
curl -fL --progress-bar "$URL" -o "$TMP/CaptureBatch.zip"
ditto -x -k "$TMP/CaptureBatch.zip" "$TMP"

# Quit a running copy (it saves its clipboard batch on quit), then replace it.
if pgrep -x CaptureBatch >/dev/null; then pkill -x CaptureBatch; sleep 1; fi
rm -rf "$DEST/CaptureBatch.app"
ditto "$TMP/CaptureBatch.app" "$DEST/CaptureBatch.app"

open "$DEST/CaptureBatch.app"
echo "Installed $DEST/CaptureBatch.app"
