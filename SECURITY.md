# Security Policy

## Supported versions

Only the latest release receives fixes. Update from
[Releases](https://github.com/wschoi89/CaptureBatch/releases/latest) or by running `install.sh` again.

## Reporting a vulnerability

Please report security issues privately, not in a public issue:
[Report a vulnerability](https://github.com/wschoi89/CaptureBatch/security/advisories/new)
(GitHub private vulnerability reporting).

Include what you found, how to reproduce it, and the CaptureBatch and macOS versions. I'll reply as soon as
I can; this is a one-person project.

## What CaptureBatch does and doesn't do

Useful context when judging the impact of an issue:

- No network access: the app never sends images, clipboard contents or anything else anywhere. The only
  web links are menu items that open GitHub in your browser.
- Permissions: Screen Recording (for `/usr/sbin/screencapture`). Shortcuts use the Carbon hot key API, so
  no Accessibility permission is requested. Input Monitoring is optional (recommended in the first-run guide)
  and only requested when you click **Allow Input Monitoring…** or turn on "New Batch After Pasting": a listen-only event tap compares each key press with ⌘V / ⌃V and nothing else;
  it cannot block or change keys, and no key is stored or logged.
- Windows: no permissions. A low-level keyboard hook compares each key press with Ctrl+V / Shift+Insert to
  notice a paste; keys are passed on unchanged and nothing is stored or logged. Captures go to
  `%LOCALAPPDATA%\CaptureBatch\batches` and are deleted after 24 hours.
- Files: captures are stored in `~/Library/Caches/CaptureBatch/batches` and deleted after 24 hours. Logs go
  to `~/Library/Logs/CaptureBatch.log`.
- `install.sh` only downloads `CaptureBatch.zip` from this repository's latest release, copies the app
  to `/Applications` (or `~/Applications`), and opens it. It never uses `sudo`. Read it before running it.
- Releases are signed with a self-signed certificate (no paid Apple Developer ID), so they are not notarized.
  Build from source if you prefer: `./build.sh`.
