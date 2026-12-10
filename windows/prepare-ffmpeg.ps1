[CmdletBinding()]
param([string]$SourceRoot=(Join-Path $PSScriptRoot "..\work\Ounce2NX"))
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$root=(Resolve-Path $SourceRoot).Path
$base="https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip"
$hashUrl="$base.sha256"
$archive=Join-Path $env:TEMP "o2n-ffmpeg-release-essentials.zip"
$hashFile="$archive.sha256"
Invoke-WebRequest $base -OutFile $archive
Invoke-WebRequest $hashUrl -OutFile $hashFile
$expected=((Get-Content $hashFile -Raw).Trim() -split "\s+")[0].ToLower()
$actual=(Get-FileHash $archive -Algorithm SHA256).Hash.ToLower()
if($actual -ne $expected){throw "FFmpeg archive SHA-256 mismatch"}
$tmp=Join-Path $env:TEMP "o2n-ffmpeg-extract"
if(Test-Path $tmp){Remove-Item -Recurse -Force $tmp}
Expand-Archive $archive -DestinationPath $tmp
$ffmpeg=Get-ChildItem $tmp -Filter ffmpeg.exe -Recurse | Select-Object -First 1
$ffprobe=Get-ChildItem $tmp -Filter ffprobe.exe -Recurse | Select-Object -First 1
if(-not $ffmpeg -or -not $ffprobe){throw "FFmpeg archive did not contain ffmpeg.exe and ffprobe.exe"}
$dest=Join-Path $root "external\ffmpeg\bin"
if(Test-Path (Split-Path $dest)){Remove-Item -Recurse -Force (Split-Path $dest)}
New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item (Join-Path $ffmpeg.DirectoryName "*") $dest -Recurse
$license=Get-ChildItem $tmp -Include LICENSE.txt, COPYING.GPLv3, README.txt -File -Recurse
foreach($f in $license){Copy-Item $f.FullName (Join-Path (Split-Path $dest) $f.Name) -Force}
& (Join-Path $dest "ffmpeg.exe") -hide_banner -encoders 2>&1 | Select-String "libvpx-vp9" | Out-Null
if($LASTEXITCODE -ne 0){throw "Bundled FFmpeg does not expose the required libvpx-vp9 encoder"}
& (Join-Path $dest "ffprobe.exe") -version | Out-Null
if($LASTEXITCODE -ne 0){throw "Bundled ffprobe smoke test failed"}
Remove-Item -Recurse -Force $tmp
Write-Host "Staged FFmpeg with libvpx-vp9 at $dest"
