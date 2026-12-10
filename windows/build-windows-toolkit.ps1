[CmdletBinding()]
param(
 [string]$Source=(Join-Path $PSScriptRoot "..\work\Ounce2NX"),
 [string]$Output=(Join-Path $PSScriptRoot "..\dist"),
 [string]$MSYS2Root=$env:MSYS2_ROOT,
 [switch]$Clean
)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$repoRoot=(Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Source=[IO.Path]::GetFullPath($Source); $Output=[IO.Path]::GetFullPath($Output)
if(-not $MSYS2Root){throw "Set MSYS2_ROOT to the MSYS2 installation root."}
$MSYS2Root=(Resolve-Path $MSYS2Root).Path
$ucrt=Join-Path $MSYS2Root "ucrt64\bin"
if(-not(Test-Path (Join-Path $ucrt "g++.exe"))){throw "MSYS2 UCRT64 compiler missing: $ucrt"}
if(-not $env:DEVKITPRO){throw "DEVKITPRO must point to the Windows devkitPro installation; run setup-devkitpro.ps1 first."}
if(-not(Test-Path (Join-Path $env:DEVKITPRO "devkitA64\bin\aarch64-none-elf-gcc.exe"))){throw "devkitA64 compiler missing"}
$env:MSYS2_ROOT=$MSYS2Root
$env:MSYSTEM="UCRT64"
$env:CHERE_INVOKING="1"
$env:DEVKITPRO_WIN=$env:DEVKITPRO
$env:PATH="$ucrt;$MSYS2Root\usr\bin;$env:DEVKITPRO\tools\bin;$env:DEVKITPRO\devkitA64\bin;$env:PATH"
foreach($tool in @("git","python","cmake","ninja","dotnet")) {
 if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Build-host tool missing: $tool"}
}
if($Clean -and (Test-Path $Source)){Remove-Item -Recurse -Force $Source}
if(-not(Test-Path (Join-Path $Source ".git"))){
 New-Item -ItemType Directory -Force (Split-Path $Source) | Out-Null
 git clone https://github.com/traumzip/Ounce2NX.git $Source
}
$pin="77a4656bf421d44cf13c8f24621562aef30b97c2"
git -C $Source fetch --quiet origin $pin
git -C $Source checkout --quiet --detach $pin
if((git -C $Source rev-parse HEAD).Trim() -ne $pin){throw "Upstream source pin mismatch"}
& (Join-Path $PSScriptRoot "apply-upstream-patches.ps1") -SourceRoot $Source
if($? -eq $false){throw "Upstream Windows patching failed"}
Push-Location $Source
try {
 bash -lc './scripts/fetch-borealis.sh'
 if($LASTEXITCODE -ne 0){throw "Borealis checkout failed"}
 Push-Location (Join-Path $Source "external\borealis")
 try {
  git submodule update --init --depth 1 library/lib/extern/SDL
  if($LASTEXITCODE -ne 0){throw "Borealis SDL2 submodule checkout failed"}
 } finally {Pop-Location}
} finally {Pop-Location}
# Build dependencies using this port's Windows adapters.
& (Join-Path $PSScriptRoot "build-hacbrewpack.ps1") -SourceRoot $Source
if($? -eq $false){throw "hacBrewPack build failed"}
& (Join-Path $PSScriptRoot "build-shader-tools.ps1") -SourceRoot $Source
if($? -eq $false){throw "Shader toolchain build failed"}
Push-Location $Source
try {
 bash -lc 'export DEVKITPRO="$(cygpath -u "$DEVKITPRO_WIN")"; ./scripts/bootstrap.sh'
 if($LASTEXITCODE -ne 0){throw "Upstream bootstrap failed"}
 bash -lc 'export DEVKITPRO="$(cygpath -u "$DEVKITPRO_WIN")"; source scripts/env.sh; export PATH="/usr/bin:$PATH"; hash -r; echo "Settings CMake: $(command -v cmake)"; cmake --version; make app'
 if($LASTEXITCODE -ne 0){throw "Switch runtime/settings build failed"}
 python scripts/collect-licenses.py settings runtime tools --out build/toolkit-licenses
 if($LASTEXITCODE -ne 0){throw "License collection failed"}
} finally {Pop-Location}
# Stage the relocatable Python runtime and the pinned extractor packages.
& (Join-Path $PSScriptRoot "prepare-python-runtime.ps1") -SourceRoot $Source
if($? -eq $false){throw "Bundled Python preparation failed"}
$search=@($ucrt,(Join-Path $MSYS2Root "usr\bin"),(Join-Path $env:DEVKITPRO "tools\bin"),(Join-Path $env:SystemRoot "System32"))
foreach($candidate in @(
 (Join-Path $MSYS2Root "mingw64\bin"),
 (Join-Path $env:DEVKITPRO "msys2\mingw64\bin"),
 (Join-Path $env:DEVKITPRO "msys2\ucrt64\bin"),
 (Join-Path $env:DEVKITPRO "msys2\usr\bin")
)){
 if(Test-Path $candidate){$search+=$candidate}
}
if($env:VCToolsRedistDir){$crt=Join-Path $env:VCToolsRedistDir "x64\Microsoft.VC143.CRT";if(Test-Path $crt){$search+= $crt}}
$args=@("--source",$Source,"--out",$Output,"--objdump",(Join-Path $ucrt "objdump.exe"),"--msys2-root",$MSYS2Root)
foreach($p in $search){$args+=@("--dll-search",$p)}
python (Join-Path $PSScriptRoot "package-toolkit.py") @args
if($LASTEXITCODE -ne 0){throw "Portable Windows toolkit packaging failed"}
