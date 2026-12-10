[CmdletBinding()]
param(
  [string]$Source = (Join-Path $PSScriptRoot "..\work\Ounce2NX"),
  [string]$Output = (Join-Path $PSScriptRoot "..\dist"),
  [switch]$Clean
)
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
$Root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Source = [IO.Path]::GetFullPath($Source)
$Output = [IO.Path]::GetFullPath($Output)
$UpstreamCommit = "77a4656bf421d44cf13c8f24621562aef30b97c2"
function Require-Command([string]$Name) {
  if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) { throw "Missing build tool: $Name" }
}
Require-Command git
Require-Command python
Require-Command cmake
Require-Command ninja
Require-Command dotnet
if (-not $env:DEVKITPRO) { throw "DEVKITPRO must point to the Windows devkitPro installation." }
if (-not (Test-Path (Join-Path $env:DEVKITPRO "devkitA64\bin\aarch64-none-elf-gcc.exe"))) {
  throw "devkitA64 compiler missing under DEVKITPRO."
}
if ($Clean -and (Test-Path $Source)) { Remove-Item -Recurse -Force $Source }
if (-not (Test-Path (Join-Path $Source ".git"))) {
  New-Item -ItemType Directory -Force (Split-Path $Source) | Out-Null
  git clone https://github.com/traumzip/Ounce2NX.git $Source
}
git -C $Source fetch --quiet origin $UpstreamCommit
git -C $Source checkout --quiet --detach $UpstreamCommit
$actual = (git -C $Source rev-parse HEAD).Trim()
if ($actual -ne $UpstreamCommit) { throw "Upstream checkout is not pinned commit $UpstreamCommit." }
$env:PATH = "$env:DEVKITPRO\tools\bin;$env:DEVKITPRO\devkitA64\bin;$env:PATH"
$env:O2N_XLATE_SELF_CONTAINED = "1"
$env:O2N_XLATE_RID = "win-x64"
$env:O2N_WINDOWS_PORT = "1"
Push-Location $Source
try {
  & python scripts\build-toolkit.py --help | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "Upstream toolkit packer preflight failed." }
  # Build Switch-targeted runtime and settings application using Windows-hosted devkitPro.
  Require-Command make
  Require-Command bash
  bash -lc "./scripts/bootstrap.sh"
  if ($LASTEXITCODE -ne 0) { throw "Upstream bootstrap failed." }
  bash -lc "source scripts/env.sh && make app"
  if ($LASTEXITCODE -ne 0) { throw "Switch runtime/settings build failed." }
  bash -lc "source scripts/env.sh && make shader-tools"
  if ($LASTEXITCODE -ne 0) { throw "Shader toolchain build failed." }
  # GUI configuration is explicitly Windows-aware upstream; build with the selected
  # CMake generator and the caller-provided SDL2 package configuration.
  cmake -S src/gui -B build/gui -G Ninja -DCMAKE_BUILD_TYPE=Release
  if ($LASTEXITCODE -ne 0) { throw "GUI CMake configure failed." }
  ninja -C build/gui ounce2nx-gui
  if ($LASTEXITCODE -ne 0) { throw "GUI build failed." }
  # The upstream packer currently audits ELF dependencies only. Do not silently
  # emit a Windows toolkit until the PE-aware packer is installed.
  if (-not (Test-Path "scripts\build-toolkit-windows.py")) {
    throw "Windows PE-aware toolkit packer is not present in this upstream checkout. Build outputs exist, but no release ZIP is emitted."
  }
  python scripts\build-toolkit-windows.py --out $Output
  if ($LASTEXITCODE -ne 0) { throw "Windows toolkit packaging failed." }
} finally { Pop-Location }
