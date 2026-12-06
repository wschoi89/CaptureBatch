#!/bin/bash
# Build a release: universal app signed with the local certificate → dist/CaptureBatch.dmg and dist/CaptureBatch.zip.
# Upload both to a GitHub release with exactly these names (install.sh downloads releases/latest/download/CaptureBatch.zip).
# See docs/RELEASING.md.
set -euo pipefail
cd "$(dirname "$0")/.."

# Every release must be signed with the same certificate; otherwise users lose Screen Recording permission on update.
if ! security find-certificate -c "CaptureBatch Local Signing" >/dev/null 2>&1; then
    echo "error: signing certificate 'CaptureBatch Local Signing' not found." >&2
    echo "Restore it from your backup (docs/RELEASING.md), or run scripts/make-signing-cert.sh for the very first release." >&2
    exit 1
fi

ARCHS="arm64 x86_64" ./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)

rm -rf dist
mkdir -p dist/dmg
ditto -c -k --keepParent build/CaptureBatch.app dist/CaptureBatch.zip
ditto build/CaptureBatch.app dist/dmg/CaptureBatch.app
ln -s /Applications dist/dmg/Applications
hdiutil create -volname "CaptureBatch $VERSION" -srcfolder dist/dmg -ov -format UDZO dist/CaptureBatch.dmg >/dev/null
rm -rf dist/dmg

echo
echo "CaptureBatch $VERSION"
(cd dist && shasum -a 256 CaptureBatch.dmg CaptureBatch.zip)
echo
echo "Next: create GitHub release v$VERSION and upload dist/CaptureBatch.dmg and dist/CaptureBatch.zip (keep the names)."
