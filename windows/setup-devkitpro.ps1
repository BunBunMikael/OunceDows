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
& $bash -lc "pacman-key --recv-keys $key --keyserver keyserver.ubuntu.com"
if($LASTEXITCODE -ne 0){throw "Could not retrieve the official devkitPro package-signing key"}
& $bash -lc "pacman-key --lsign-key $key"
if($LASTEXITCODE -ne 0){throw "Could not locally sign the devkitPro package key"}
# devkitPro's download endpoints require the documented dkp-buildscript user agent.
$keyring=Join-Path $env:TEMP "devkitpro-keyring.pkg.tar.xz"
Invoke-WebRequest "https://downloads.devkitpro.org/devkitpro-keyring.pkg.tar.xz" -UserAgent "dkp-buildscript" -OutFile $keyring
$keyringPosix=& (Join-Path $MSYS2Root "usr\bin\cygpath.exe") -u $keyring
& $bash -lc "pacman -U --noconfirm '$keyringPosix'"
if($LASTEXITCODE -ne 0){throw "Could not install the official devkitPro keyring"}
$confText=[IO.File]::ReadAllText($conf)
$nl=[Environment]::NewLine
$browserUA='Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
$browserXfer='XferCommand = /usr/bin/curl -A "'+$browserUA+'" --retry 3 --retry-delay 2 -L -C - -f -o %o %u'
$dkpXfer='XferCommand = /usr/bin/curl -A dkp-buildscript --retry 3 --retry-delay 2 -L -C - -f -o %o %u'
if($confText -match '(?m)^XferCommand\\s*='){
 $confText=[regex]::Replace($confText,'(?m)^XferCommand\\s*=.*$',$browserXfer,1)
}else{
 $confText=$confText.Replace("[options]","[options]"+$nl+$browserXfer)
}
if(-not $confText.Contains("[dkp-libs]")){
 $confText=$confText.TrimEnd()+$nl+$nl+'[dkp-libs]'+$nl+'Server = https://downloads.devkitpro.org/packages'+$nl
}
if(-not $confText.Contains("[dkp-windows]")){
 $confText=$confText.TrimEnd()+$nl+$nl+'[dkp-windows]'+$nl+'Server = https://downloads.devkitpro.org/packages/windows'+$nl
}
[IO.File]::WriteAllText($conf,$confText,(New-Object System.Text.UTF8Encoding($false)))
& $bash -lc "pacman -Sy --noconfirm"
if($LASTEXITCODE -ne 0){throw "Could not synchronize devkitPro package repositories"}
$confText=[IO.File]::ReadAllText($conf)
$confText=[regex]::Replace($confText,'(?m)^XferCommand\\s*=.*
& $bash -lc "pacman -S --needed --noconfirm switch-dev devkitA64 dkp-toolchain-vars libnx deko3d switch-tools switch-mesa switch-libdrm_nouveau switch-sdl2"
if($LASTEXITCODE -ne 0){throw "Could not install the Switch development toolchain"}
$env:DEVKITPRO=Join-Path $MSYS2Root "opt\devkitpro"
$env:DEVKITA64=Join-Path $env:DEVKITPRO "devkitA64"
$env:PATH="$(Join-Path $env:DEVKITPRO 'tools\bin');$(Join-Path $env:DEVKITA64 'bin');$env:PATH"
$required=@("aarch64-none-elf-gcc","npdmtool","nacptool","elf2nro","elf2nso")
foreach($tool in $required){if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Required devkitPro executable is missing after installation: $tool"}}
if($env:GITHUB_ENV){
 $nl=[Environment]::NewLine
 $envText="DEVKITPRO=$env:DEVKITPRO"+$nl+"DEVKITA64=$env:DEVKITA64"+$nl
 [IO.File]::AppendAllText($env:GITHUB_ENV,$envText,(New-Object System.Text.UTF8Encoding($false)))
}
Write-Host "Installed devkitPro Switch toolchain at $env:DEVKITPRO"
,$dkpXfer,1)
[IO.File]::WriteAllText($conf,$confText,(New-Object System.Text.UTF8Encoding($false)))
& $bash -lc "pacman -S --needed --noconfirm switch-dev devkitA64 dkp-toolchain-vars libnx deko3d switch-tools switch-mesa switch-libdrm_nouveau switch-sdl2"
if($LASTEXITCODE -ne 0){throw "Could not install the Switch development toolchain"}
$env:DEVKITPRO=Join-Path $MSYS2Root "opt\devkitpro"
$env:DEVKITA64=Join-Path $env:DEVKITPRO "devkitA64"
$env:PATH="$(Join-Path $env:DEVKITPRO 'tools\bin');$(Join-Path $env:DEVKITA64 'bin');$env:PATH"
$required=@("aarch64-none-elf-gcc","npdmtool","nacptool","elf2nro","elf2nso")
foreach($tool in $required){if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Required devkitPro executable is missing after installation: $tool"}}
if($env:GITHUB_ENV){
 $nl=[Environment]::NewLine
 $envText="DEVKITPRO=$env:DEVKITPRO"+$nl+"DEVKITA64=$env:DEVKITA64"+$nl
 [IO.File]::AppendAllText($env:GITHUB_ENV,$envText,(New-Object System.Text.UTF8Encoding($false)))
}
Write-Host "Installed devkitPro Switch toolchain at $env:DEVKITPRO"
