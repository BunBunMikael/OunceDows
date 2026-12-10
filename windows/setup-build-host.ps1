[CmdletBinding()]
param(
 [string]$MSYS2Root="C:\msys64",
 [switch]$InstallMSYS2
)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
if(-not(Test-Path (Join-Path $MSYS2Root "usr\bin\bash.exe"))){
 if(-not $InstallMSYS2){throw "MSYS2 not found. Re-run with -InstallMSYS2 to install the build-host environment."}
 $installer=Join-Path $env:TEMP "msys2-x86_64-latest.exe"
 Invoke-WebRequest "https://github.com/msys2/msys2-installer/releases/latest/download/msys2-x86_64-latest.exe" -OutFile $installer
 $proc=Start-Process -FilePath $installer -ArgumentList @("in","--confirm-command","--accept-messages","--root",$MSYS2Root) -Wait -PassThru
 if($proc.ExitCode -ne 0){throw "MSYS2 installer failed with exit code $($proc.ExitCode)"}
}
$bash=Join-Path $MSYS2Root "usr\bin\bash.exe"
$packages=@(
 "mingw-w64-ucrt-x86_64-toolchain",
 "mingw-w64-ucrt-x86_64-cmake",
 "mingw-w64-ucrt-x86_64-ninja",
 "mingw-w64-ucrt-x86_64-meson",
 "mingw-w64-ucrt-x86_64-python",
 "mingw-w64-ucrt-x86_64-python-pip",
 "mingw-w64-ucrt-x86_64-python-mako",
 "bison",
 "flex",
 "mingw-w64-ucrt-x86_64-binutils",
 "mingw-w64-ucrt-x86_64-yasm",
 "mingw-w64-ucrt-x86_64-pkgconf",
 "mingw-w64-x86_64-gcc-libs",
 "mingw-w64-x86_64-crt",
 "mingw-w64-x86_64-libwinpthread",
 "mingw-w64-x86_64-openssl",
 "mingw-w64-x86_64-zlib",
 "mingw-w64-ucrt-x86_64-make",
 "git",
 "patch",
 "coreutils",
 "tar",
 "curl",
 "zip",
 "unzip",
 "xz",
 "gnupg"
)
& $bash -lc "pacman -Syu --noconfirm"
if($LASTEXITCODE -ne 0){throw "MSYS2 base update failed; close terminals and rerun setup if MSYS2 requested a restart."}
& $bash -lc ("pacman -S --needed --noconfirm " + ($packages -join " "))
if($LASTEXITCODE -ne 0){throw "MSYS2 UCRT64 dependency installation failed"}
Write-Host "MSYS2 UCRT64 build tools installed at $MSYS2Root"
Write-Host "Install Windows devkitPro separately and set DEVKITPRO; it supplies the Switch cross-compiler and Switch libraries."
Write-Host "Install the .NET 10 SDK on the build host; the native Windows GUI is compiled with UCRT64 MinGW."
