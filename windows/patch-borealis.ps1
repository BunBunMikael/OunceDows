[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$SourceRoot)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$root=(Resolve-Path $SourceRoot).Path
$file=Join-Path $root "external\borealis\library\lib\extern\yoga\cmake\project-defaults.cmake"
if(-not(Test-Path $file)){throw "Pinned Borealis Yoga MSVC defaults were not found: $file"}
$body=[IO.File]::ReadAllText($file)
$old="    /WX"
$new="    /WX-"
if(-not $body.Contains($old)){
 if($body.Contains($new)){Write-Host "Borealis MSVC warning policy already patched";return}
 throw "Pinned Borealis warning policy changed; refusing an unreviewed patch"
}
if(([regex]::Matches($body,[regex]::Escape($old))).Count -ne 1){throw "Expected exactly one Borealis MSVC /WX option"}
$body=$body.Replace($old,$new)
[IO.File]::WriteAllText($file,$body,(New-Object System.Text.UTF8Encoding($false)))
Write-Host "Patched pinned Borealis Yoga MSVC warning policy (third-party warnings are not fatal)"
