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
- **Starts fresh by itself.** Once you paste, the count resets to 0 and the next capture starts a new batch
  (on the Mac this needs the Input Monitoring permission, recommended in the first-run guide). Without a paste, the same happens a minute
  after your last capture (adjustable). The pasted batch stays on the clipboard until you copy something else.
- **Tiny and private.** Under 1 MB, no dependencies, no network access, no account. Your images never
  leave your Mac.

Works on macOS 13 Ventura or later, Apple Silicon and Intel, and on **Windows 10 and 11** (see [Windows](#windows)).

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
2. **Allow paste detection (recommended).** Click **Allow Input Monitoring…** and turn on CaptureBatch, so that
   a paste (⌘V, or ⌃V as Claude Code uses in a terminal) starts a new batch right away. CaptureBatch relaunches
   by itself once it is allowed. It only checks for ⌘V and ⌃V (see [How it works](#how-it-works)); you can skip this and new batches start by time instead.
3. **Capture.** Press **⌃⇧4** and drag over an area. Space picks a window, Esc cancels.
4. **Paste.** Press **⌘V** once in your chat box.

Optionally tick **Open at login**. Opening CaptureBatch again (from Finder or Spotlight) shows the guide again.

## Using it

The menu bar shows a camera icon and the number of images in the current batch. The menu also shows how
long you have to add another capture to it.

| Action | How |
|---|---|
| Capture | ⌃⇧4, or **Capture** in the menu |
| Paste the batch | ⌘V in any chat box (repeat to paste the same batch elsewhere) |
| Start over | Paste (with Input Monitoring allowed), wait a minute, or press ⌃⇧0 / **New Batch** right away |
| See what's in the batch | Open the menu: your captures appear as a row of thumbnails |
| Remove one capture | Click the ✕ on its thumbnail (or **Delete Last Image**) |
| Look at a capture full size | Click its thumbnail (opens in Preview) |
| Copy the batch again | **Copy Batch** (if something else replaced the clipboard) |

After you paste, or one minute after the last capture, the batch ends: the count goes back to 0, and the
images stay on the clipboard so you can still paste them again. ⌃⇧0 / **New Batch** also clears them from the clipboard. Change the
delay (30 seconds to 5 minutes, or never) in **Settings → Start New Batch After**.

### Settings

- **Shortcuts…**: record any combination that includes ⌘, ⌃ or ⌥. CaptureBatch warns you if another app
  already uses it or if it is a macOS screenshot shortcut.
- **Copy After Every Capture** (on): the clipboard always holds the whole batch. Turn off to copy only via
  **Copy Batch**.
- **Start New Batch After** (1 minute): how long after the last capture the batch ends and the count resets.
- **New Batch After Pasting**: asks for Input Monitoring permission, then every ⌘V or ⌃V paste of the batch ends it.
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
- Watching the clipboard cannot tell when you paste: macOS and other apps read it right after every copy,
  which looks the same as a paste. So, with Input Monitoring allowed, CaptureBatch notices the ⌘V key press
  itself (⌃V too, which Claude Code and Codex use to paste images in a terminal) through a listen-only event
  tap: it cannot block or change keys, compares each key press with ⌘V / ⌃V only, and stores or logs nothing. It ends the batch only if the clipboard still holds it. Without the
  permission, new batches are based on time.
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
tccutil reset ListenEvent io.github.wschoi89.CaptureBatch
```

## Windows

The Windows version works the same way: press **Ctrl+Shift+4**, drag over an area, repeat, then press
**Ctrl+V** once in ChatGPT, Claude or Claude Code; the next capture starts a new batch. It lives in the notification area (bottom right of the
taskbar); its icon shows the number of images in the batch. Windows 10 and 11, nothing else to install.

### Install on Windows

**One line in PowerShell** (recommended):

```powershell
irm https://raw.githubusercontent.com/wschoi89/CaptureBatch/main/windows/install.ps1 | iex
```

Installs into `%LOCALAPPDATA%\Programs\CaptureBatch` (no admin rights), adds a Start menu entry and opens
the app. Run the same line again to update. [Read the script](windows/install.ps1) first if you like.

**Or download** `CaptureBatch-Windows.zip` from the [latest release](../../releases/latest), unzip it and run
`CaptureBatch.exe`. The app is not code-signed, so SmartScreen may say "Windows protected your PC": click
**More info → Run anyway** once.

**Or build from source** with the C# compiler that ships with Windows (no Visual Studio needed):

```powershell
powershell -ExecutionPolicy Bypass -File windows\build.ps1     # → windows\build\CaptureBatch.exe
```

### Differences from the Mac version

| | macOS | Windows |
|---|---|---|
| Shortcuts | ⌃⇧4 capture, ⌃⇧0 new batch | Ctrl+Shift+4 capture, Ctrl+Shift+0 new batch |
| Paste | ⌘V | Ctrl+V |
| Area selection | macOS `screencapture` | CaptureBatch's own overlay: the screen freezes, drag over an area; Space picks a window, Esc or right-click cancels |
| Permission | Screen Recording; Input Monitoring (optional, for a new batch after ⌘V / ⌃V) | none needed |
| After a paste | needs Input Monitoring | always: Ctrl+V, Ctrl+Shift+V or Shift+Insert ends the batch |
| Count | next to the menu bar icon | inside the tray icon (a camera when the batch is empty) |
| Images | `~/Library/Caches/CaptureBatch/batches/` | `%LOCALAPPDATA%\CaptureBatch\batches\` |
| Log | `~/Library/Logs/CaptureBatch.log` | `%LOCALAPPDATA%\CaptureBatch\CaptureBatch.log` |
| Settings | `defaults` | registry, `HKCU\Software\CaptureBatch` |

On the clipboard the batch is a file list, the same thing Explorer puts there when you copy several files,
plus the paths as text for terminals (**Also Copy Paths as Text**). To notice a paste, a low-level keyboard
hook compares each key press with Ctrl+V / Shift+Insert; it changes no keys and stores or logs nothing.
Pasting with the mouse (right-click → Paste) is not noticed; the batch then ends after the delay. Multiple displays with different scaling
are supported; captures are taken at full resolution.

**Can't see the icon?** Windows hides new tray icons: click **^** next to the clock and drag the CaptureBatch
icon onto the taskbar.

**Shortcut does nothing?** Another app may already use it (the menu then shows a ⚠). Pick a different one in
**Settings → Shortcuts…**. Note that Ctrl+Shift+4 is taken over in every app while CaptureBatch runs; in
Excel it is normally the currency format.

### Uninstall on Windows

Quit CaptureBatch from its menu, then in PowerShell:

```powershell
Remove-Item -Recurse "$env:LOCALAPPDATA\Programs\CaptureBatch", "$env:LOCALAPPDATA\CaptureBatch", "HKCU:\Software\CaptureBatch"
Remove-Item "$([Environment]::GetFolderPath('Programs'))\CaptureBatch.lnk"
Remove-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run -Name CaptureBatch -ErrorAction SilentlyContinue
```

## Development

```bash
./build.sh                          # build/CaptureBatch.app for this Mac
ARCHS="arm64 x86_64" ./build.sh     # universal build
scripts/release.sh                  # dist/CaptureBatch.dmg + .zip, see docs/RELEASING.md
```

Windows (C# / WinForms on .NET Framework 4.8, built with the `csc.exe` included in Windows):

```powershell
powershell -ExecutionPolicy Bypass -File windows\build.ps1            # windows\build\CaptureBatch.exe
powershell -ExecutionPolicy Bypass -File windows\build.ps1 -Release   # also dist\CaptureBatch-Windows.zip
```

Run `scripts/make-signing-cert.sh` once so rebuilds keep the Screen Recording permission. Otherwise the app
is signed ad-hoc and macOS asks again after every build.

## License

[MIT](LICENSE)
