[CmdletBinding()]
param([string]$MSYS2Root=$env:MSYS2_ROOT)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
if(-not $MSYS2Root){throw "Set MSYS2_ROOT before installing devkitPro packages."}
$MSYS2Root=(Resolve-Path $MSYS2Root).Path
$bash=Join-Path $MSYS2Root "usr\bin\bash.exe"
$conf=Join-Path $MSYS2Root "etc\pacman.conf"
if(-not(Test-Path $bash) -or -not(Test-Path $conf)){throw "MSYS2 installation is incomplete: $MSYS2Root"}
$env:MSYS2_ROOT=$MSYS2Root
$env:MSYSTEM="UCRT64"
$env:CHERE_INVOKING="1"
$env:PATH="$(Join-Path $MSYS2Root 'ucrt64\bin');$(Join-Path $MSYS2Root 'usr\bin');$env:PATH"
$key="BC26F752D25B92CE272E0F44F7FD5492264BB9D0"
& $bash -lc "pacman-key --recv-keys $key --keyserver hkps://keyserver.ubuntu.com"
if($LASTEXITCODE -ne 0){throw "Could not retrieve the devkitPro package-signing key"}
$fingerprint=(& $bash -lc "pacman-key --finger $key" 2>&1 | Out-String)
if(-not ($fingerprint -replace "\s","").Contains($key)){throw "The devkitPro package-signing key fingerprint did not match the pinned key"}
& $bash -lc "pacman-key --lsign-key $key"
if($LASTEXITCODE -ne 0){throw "Could not locally sign the devkitPro package key"}
$keyring=Join-Path $env:TEMP "devkitpro-keyring.pkg.tar.xz"
Invoke-WebRequest "https://pkg.devkitpro.org/devkitpro-keyring.pkg.tar.xz" -OutFile $keyring
$keyringPosix=& (Join-Path $MSYS2Root "usr\bin\cygpath.exe") -u $keyring
& $bash -lc "pacman -U --noconfirm '$keyringPosix'"
if($LASTEXITCODE -ne 0){throw "Could not install the official devkitPro keyring"}
$confText=[IO.File]::ReadAllText($conf)
if(-not $confText.Contains("[dkp-libs]")){
 $nl=[Environment]::NewLine
 $confText=$confText.TrimEnd()+$nl+$nl+'[dkp-libs]'+$nl+'Server = https://pkg.devkitpro.org/packages'+$nl+$nl+'[dkp-windows]'+$nl+'Server = https://pkg.devkitpro.org/packages/windows/$arch/'+$nl
 [IO.File]::WriteAllText($conf,$confText,(New-Object System.Text.UTF8Encoding($false)))
}
& $bash -lc "pacman -Sy --noconfirm"
if($LASTEXITCODE -ne 0){throw "Could not synchronize devkitPro package repositories"}
& $bash -lc "pacman -S --needed --noconfirm switch-dev devkitA64 dkp-toolchain-vars libnx deko3d switch-tools switch-mesa switch-libdrm_nouveau switch-sdl2"
if($LASTEXITCODE -ne 0){throw "Could not install the Switch development toolchain"}
$env:DEVKITPRO=Join-Path $MSYS2Root "opt\devkitpro"
$env:DEVKITA64=Join-Path $env:DEVKITPRO "devkitA64"
$env:PATH="$(Join-Path $env:DEVKITPRO 'tools\bin');$(Join-Path $env:DEVKITA64 'bin');$env:PATH"
$required=@(
 (Join-Path $env:DEVKITA64 "bin\aarch64-none-elf-gcc.exe"),
 (Join-Path $env:DEVKITPRO "tools\bin\npdmtool.exe"),
 (Join-Path $env:DEVKITPRO "tools\bin\nacptool.exe"),
 (Join-Path $env:DEVKITPRO "tools\bin\elf2nro.exe"),
 (Join-Path $env:DEVKITPRO "tools\bin\elf2nso.exe")
)
foreach($file in $required){if(-not(Test-Path $file)){throw "Required devkitPro executable is missing after installation: $file"}}
if($env:GITHUB_ENV){
 $nl=[Environment]::NewLine
 $envText="DEVKITPRO=$env:DEVKITPRO"+$nl+"DEVKITA64=$env:DEVKITA64"+$nl
 [IO.File]::AppendAllText($env:GITHUB_ENV,$envText,(New-Object System.Text.UTF8Encoding($false)))
}
Write-Host "Installed devkitPro Switch toolchain at $env:DEVKITPRO"
