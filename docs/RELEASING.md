# Releasing

CaptureBatch is not notarized (that needs a paid Apple Developer account). Releases are signed with a
self-signed certificate instead. It does not remove the Gatekeeper warning, but it gives the app a fixed
identity, so users keep their Screen Recording permission across updates.

**Every release must be signed with the same certificate.** If it changes, every user has to grant
Screen Recording permission again.

## One-time setup

```bash
scripts/make-signing-cert.sh      # creates "CaptureBatch Local Signing" in the login keychain
```

Back it up (you will be asked for a password to protect the file) and keep the `.p12` somewhere safe:

```bash
security export -k ~/Library/Keychains/login.keychain-db -t identities -f pkcs12 -o ~/CaptureBatch-signing.p12
```

On a new Mac, restore it with:

```bash
security import ~/CaptureBatch-signing.p12 -k ~/Library/Keychains/login.keychain-db -T /usr/bin/codesign
```

## Each release

1. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. `scripts/release.sh` → `dist/CaptureBatch.dmg` and `dist/CaptureBatch.zip` (universal: Apple Silicon + Intel).
3. Create a GitHub release `vX.Y.Z` and upload both files **with these exact names**
   (`install.sh` downloads `releases/latest/download/CaptureBatch.zip`).
4. Publishing the release runs the **Windows** GitHub Actions workflow, which builds
   `CaptureBatch-Windows.zip` (same version, read from `Resources/Info.plist`) and attaches it to the release
   (`windows/install.ps1` downloads `releases/latest/download/CaptureBatch-Windows.zip`). Check that it
   appears under the release assets. To build it by hand instead, run
   `powershell -ExecutionPolicy Bypass -File windows\build.ps1 -Release` on Windows and upload
   `dist\CaptureBatch-Windows.zip`.

## App icon

`swift scripts/make-icon.swift` regenerates `Resources/AppIcon.icns` (and `AppIcon-512.png` for the README).

`swift scripts/make-demo-gif.swift` regenerates `docs/demo.gif`, the illustrated demo at the top of the README.
