<#
  Builds windows\build\CaptureBatch.exe with the C# compiler that ships with Windows (.NET Framework 4.8).
  Nothing to install: no Visual Studio, no .NET SDK.

    powershell -ExecutionPolicy Bypass -File windows\build.ps1            # build
    powershell -ExecutionPolicy Bypass -File windows\build.ps1 -Release   # also dist\CaptureBatch-Windows.zip
#>
param([switch]$Release)
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Split-Path -Parent $here
$build = Join-Path $here 'build'
$obj = Join-Path $build 'obj'
New-Item -ItemType Directory -Force -Path $obj | Out-Null

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw '.NET Framework 4.x C# compiler not found (csc.exe).' }

# One version for both platforms: CFBundleShortVersionString in Resources/Info.plist.
[xml]$plist = Get-Content -Raw (Join-Path $repo 'Resources\Info.plist')
$node = $plist.SelectSingleNode("/plist/dict/key[.='CFBundleShortVersionString']/following-sibling::string[1]")
if (-not $node) { throw 'CFBundleShortVersionString not found in Resources/Info.plist' }
$version = $node.InnerText
$numeric = ($version -split '[^0-9.]')[0]
@"
[assembly: System.Reflection.AssemblyVersion("$numeric")]
[assembly: System.Reflection.AssemblyFileVersion("$numeric")]
[assembly: System.Reflection.AssemblyInformationalVersion("$version")]
"@ | Set-Content -Encoding UTF8 (Join-Path $obj 'Version.cs')

# App icon: a multi-size .ico (PNG-compressed entries) from the Mac icon artwork.
Add-Type -AssemblyName System.Drawing
$png = Join-Path $repo 'Resources\AppIcon-512.png'
$ico = Join-Path $obj 'AppIcon.ico'
$src = [System.Drawing.Image]::FromFile($png)
try {
    $sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
    $images = foreach ($s in $sizes) {
        $bmp = New-Object System.Drawing.Bitmap $s, $s
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = 'HighQualityBicubic'
        $g.SmoothingMode = 'HighQuality'
        $g.PixelOffsetMode = 'HighQuality'
        $g.DrawImage($src, 0, 0, $s, $s)
        $g.Dispose()
        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        , $ms.ToArray()
    }
} finally { $src.Dispose() }
$out = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter $out
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]
    $d = if ($s -ge 256) { 0 } else { $s }
    $w.Write([byte]$d); $w.Write([byte]$d); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]$images[$i].Length); $w.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($img in $images) { $w.Write($img) }
$w.Flush()
[System.IO.File]::WriteAllBytes($ico, $out.ToArray())

$exe = Join-Path $build 'CaptureBatch.exe'
$sources = @(Get-ChildItem (Join-Path $here 'src') -Filter *.cs | ForEach-Object { $_.FullName }) + (Join-Path $obj 'Version.cs')
$cscArgs = @(
    '/nologo', '/target:winexe', '/optimize+', '/platform:anycpu', '/utf8output', '/codepage:65001',
    "/out:$exe",
    "/win32icon:$ico",
    "/win32manifest:$(Join-Path $here 'app.manifest')",
    "/resource:$png,AppIcon.png",
    '/reference:System.dll', '/reference:System.Core.dll', '/reference:System.Drawing.dll', '/reference:System.Windows.Forms.dll'
) + $sources
& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "csc failed ($LASTEXITCODE)" }
Write-Host "Built $exe ($version, $([math]::Round((Get-Item $exe).Length / 1KB)) KB)"

if ($Release) {
    $dist = Join-Path $repo 'dist'
    New-Item -ItemType Directory -Force -Path $dist | Out-Null
    $zip = Join-Path $dist 'CaptureBatch-Windows.zip'
    if (Test-Path $zip) { Remove-Item $zip }
    Compress-Archive -Path $exe -DestinationPath $zip
    Write-Host "Packed $zip"
}
