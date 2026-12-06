#!/bin/bash
# Build CaptureBatch.app with swiftc (no Xcode project needed; Command Line Tools are enough).
#
#   ./build.sh                     # this Mac's architecture → build/CaptureBatch.app
#   ARCHS="arm64 x86_64" ./build.sh  # universal (Apple Silicon + Intel), used by scripts/release.sh
#
# Run it with `open build/CaptureBatch.app` (not the binary directly): Screen Recording permission
# is granted to the app bundle.
set -euo pipefail
cd "$(dirname "$0")"

ARCHS="${ARCHS:-$(uname -m)}"
APP=build/CaptureBatch.app
rm -rf "$APP" build/bin
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/bin

bins=()
for arch in $ARCHS; do
    swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" Sources/*.swift -o "build/bin/CaptureBatch-$arch"
    bins+=("build/bin/CaptureBatch-$arch")
done
lipo -create "${bins[@]}" -output "$APP/Contents/MacOS/CaptureBatch"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Sign with the local certificate from scripts/make-signing-cert.sh if present. A fixed certificate keeps the
# app's identity stable, so Screen Recording permission survives rebuilds and updates. Otherwise ad-hoc
# (identity = binary hash: permission must be granted again after every build).
IDENTITY="CaptureBatch Local Signing"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    echo "note: '$IDENTITY' not found, signing ad-hoc (run scripts/make-signing-cert.sh once to fix)" >&2
    codesign --force --sign - "$APP"
fi

echo "built $(pwd)/$APP ($(lipo -archs "$APP/Contents/MacOS/CaptureBatch"))"
codesign -d -r- "$APP" 2>&1 | grep designated
