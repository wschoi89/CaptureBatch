<p align="center"><img src="Resources/AppIcon-512.png" width="128" alt="CaptureBatch icon"></p>

<h1 align="center">CaptureBatch</h1>

<p align="center">Take several screenshots, then attach them all to ChatGPT, Claude or Claude Code with a single ⌘V.</p>

<p align="center"><img src="docs/demo.gif" width="720" alt="Capture a chart, scroll down and capture a table, switch to Terminal and capture an error, then paste all three into an AI chat with one ⌘V"></p>

Pasting screenshots into an AI chat one at a time is slow: capture, switch, paste, switch back, repeat.
CaptureBatch is a small menu bar app that collects your captures into a batch and keeps the whole batch on
the clipboard. Paste once and every screenshot is attached as its own image, in order.

- **One shortcut, many captures.** Press ⌃⇧4 (changeable), drag over an area, repeat as often as you like.
- **One paste.** ⌘V in ChatGPT, Claude or Claude Code attaches every image separately.
- **See before you paste.** The menu shows your captures as a row of thumbnails; click ✕ to drop one.
- **Starts fresh by itself.** A minute after your last capture the count resets to 0 and the next capture
  starts a new batch (the delay is adjustable). The previous batch stays on the clipboard until you copy
  something else.
- **Tiny and private.** Under 1 MB, no dependencies, no network access, no account. Your images never
  leave your Mac.

Works on macOS 13 Ventura or later, Apple Silicon and Intel.

## Install

CaptureBatch is free and open source, but it is not notarized by Apple (that needs a paid developer account).
macOS will therefore ask you to confirm the first time you open it. Pick one of these:

### Option 1: Download (recommended)

1. Download **CaptureBatch.dmg** from the [latest release](../../releases/latest).
2. Open it and drag **CaptureBatch** into **Applications**.
3. Open CaptureBatch. macOS says it cannot verify the app: click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to
   "CaptureBatch was blocked". Confirm with your password.

You only do this once. Updates keep working without it.

<!-- TODO: screenshots of steps 3 and 4 -->

### Option 2: One line in Terminal

```bash
curl -fsSL https://raw.githubusercontent.com/wschoi89/CaptureBatch/main/install.sh | bash
```

Downloads the latest release into Applications and opens it. Run the same line again to update.
[Read the script](install.sh) first if you like.

### Option 3: Build from source

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/wschoi89/CaptureBatch.git
cd CaptureBatch
./build.sh
open build/CaptureBatch.app
```

## First run

A short guide opens on first launch:

1. **Allow Screen Recording.** macOS requires it for any app that captures the screen. Click **Allow…**,
   turn on CaptureBatch in System Settings, then click **Relaunch**.
2. **Capture.** Press **⌃⇧4** and drag over an area. Space picks a window, Esc cancels.
3. **Paste.** Press **⌘V** once in your chat box.

Optionally tick **Open at login**. Opening CaptureBatch again (from Finder or Spotlight) shows the guide again.

## Using it

The menu bar shows a camera icon and the number of images in the current batch. The menu also shows how
long you have to add another capture to it.

| Action | How |
|---|---|
| Capture | ⌃⇧4, or **Capture** in the menu |
| Paste the batch | ⌘V in any chat box (repeat to paste the same batch elsewhere) |
| Start over | Wait a minute (the count goes back to 0), or press ⌃⇧0 / **New Batch** right away |
| See what's in the batch | Open the menu: your captures appear as a row of thumbnails |
| Remove one capture | Click the ✕ on its thumbnail (or **Delete Last Image**) |
| Look at a capture full size | Click its thumbnail (opens in Preview) |
| Copy the batch again | **Copy Batch** (if something else replaced the clipboard) |

One minute after the last capture the batch ends: the count goes back to 0, and the images stay on the
clipboard so you can still paste them. ⌃⇧0 / **New Batch** also clears them from the clipboard. Change the
delay (30 seconds to 5 minutes, or never) in **Settings → Start New Batch After**.

### Settings

- **Shortcuts…**: record any combination that includes ⌘, ⌃ or ⌥. CaptureBatch warns you if another app
  already uses it or if it is a macOS screenshot shortcut.
- **Copy After Every Capture** (on): the clipboard always holds the whole batch. Turn off to copy only via
  **Copy Batch**.
- **Start New Batch After** (1 minute): how long after the last capture the batch ends and the count resets.
- **Also Copy Paths as Text (for Terminal)** (on): needed for Claude Code in macOS Terminal (see below).
- **Open at Login**.

## Where it works

| App | Result |
|---|---|
| ChatGPT (web, Chrome) | ✅ every image attached, in order |
| Claude (web, Chrome) | ✅ every image attached, in order |
| Claude Code (macOS Terminal) | ✅ with "Also Copy Paths as Text" on |
| Claude Code (other terminals tested) | ✅ |
| Codex CLI | ✅ |

Tested on macOS 26. Reports for other apps, browsers and terminals are welcome (see [Feedback](#feedback)).

## How it works

- Captures use the built-in `screencapture` tool, so area selection, multiple displays and Retina behave
  exactly like ⌘⇧4.
- Images are saved to `~/Library/Caches/CaptureBatch/batches/`. Folders older than 24 hours are removed at
  launch.
- After each capture the batch is written to the clipboard as a list of file URLs, the same thing Finder
  puts there when you copy several files. Chat apps attach each file.
- The first item also carries the file paths as plain text. macOS Terminal pastes nothing when the clipboard
  holds only files. With the paths it pastes them, and Claude Code turns image paths into attachments.
  Browsers attach the files and ignore the text.
- CaptureBatch cannot tell when you paste: macOS and other apps read the clipboard right after every copy,
  which looks the same as a paste. That is why new batches are based on time instead.
- Global shortcuts use the Carbon hot key API: no Accessibility permission, and normal keys are never
  intercepted.

## Troubleshooting

- **I can't see the menu bar icon.** On Macs with a notch, a full menu bar hides new icons behind it.
  ⌘-drag other icons to make room, or remove some.
- **Captures come out as just the wallpaper, or the guide keeps asking for permission.** Turn CaptureBatch on
  in System Settings → Privacy & Security → Screen & System Audio Recording, then relaunch it.
- **The shortcut does nothing.** Another app (or a key remapper such as Karabiner) may own that combination.
  Pick a different one in **Shortcuts…**.
- **Log file:** `~/Library/Logs/CaptureBatch.log` records each capture and clipboard write.

## Feedback

Ideas, apps that should work, or anything that is broken: please tell me.

- In the app: **Send Feedback…** or **Report a Problem…** in the menu opens a GitHub issue with your
  CaptureBatch and macOS versions already filled in.
- Or directly: [suggest an idea](../../issues/new?template=feature_request.yml) ·
  [report a problem](../../issues/new?template=bug_report.yml)

## Uninstall

Quit CaptureBatch, delete it from Applications, then optionally:

```bash
rm -rf ~/Library/Caches/CaptureBatch ~/Library/Logs/CaptureBatch.log
defaults delete io.github.wschoi89.CaptureBatch
tccutil reset ScreenCapture io.github.wschoi89.CaptureBatch
```

## Development

```bash
./build.sh                          # build/CaptureBatch.app for this Mac
ARCHS="arm64 x86_64" ./build.sh     # universal build
scripts/release.sh                  # dist/CaptureBatch.dmg + .zip, see docs/RELEASING.md
```

Run `scripts/make-signing-cert.sh` once so rebuilds keep the Screen Recording permission. Otherwise the app
is signed ad-hoc and macOS asks again after every build.

## License

[MIT](LICENSE)
