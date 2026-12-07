# Install or update CaptureBatch for Windows from the latest GitHub release.
#
#   irm https://raw.githubusercontent.com/wschoi89/CaptureBatch/main/windows/install.ps1 | iex
#
# Installs to %LOCALAPPDATA%\Programs\CaptureBatch (no admin rights), adds a Start menu shortcut and
# opens the app. Files downloaded this way carry no "downloaded from the internet" mark, so Windows
# SmartScreen does not block the unsigned app. Read this script before running it.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$repo = if ($env:CAPTUREBATCH_REPO) { $env:CAPTUREBATCH_REPO } else { 'wschoi89/CaptureBatch' }
$url = "https://github.com/$repo/releases/latest/download/CaptureBatch-Windows.zip"
$dest = Join-Path $env:LOCALAPPDATA 'Programs\CaptureBatch'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('CaptureBatch-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
    Write-Host "Downloading $url"
    $zip = Join-Path $tmp 'CaptureBatch-Windows.zip'
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip
    Expand-Archive -Path $zip -DestinationPath $tmp -Force

    # Quit a running copy (its batch is kept on disk), then replace it.
    $running = Get-Process -Name CaptureBatch -ErrorAction SilentlyContinue
    if ($running) { $running | Stop-Process -Force; Start-Sleep -Seconds 1 }
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $exe = Join-Path $dest 'CaptureBatch.exe'
    Copy-Item -Force (Join-Path $tmp 'CaptureBatch.exe') $exe

    $lnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'CaptureBatch.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($lnk)
    $shortcut.TargetPath = $exe
    $shortcut.WorkingDirectory = $dest
    $shortcut.Description = 'Capture several screenshots, paste them all with one Ctrl+V'
    $shortcut.Save()

    Start-Process $exe
    Write-Host "Installed $exe"
} finally {
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $tmp
}
