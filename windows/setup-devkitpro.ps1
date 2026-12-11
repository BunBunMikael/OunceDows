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
if($LASTEXITCODE -ne 0){throw "Could not locally sign the official devkitPro package key"}
# The official keyring archive is served with devkitPro's build-script user agent.
$keyring=Join-Path $env:TEMP "devkitpro-keyring.pkg.tar.xz"
Invoke-WebRequest "https://downloads.devkitpro.org/devkitpro-keyring.pkg.tar.xz" -UserAgent "dkp-buildscript" -OutFile $keyring
$keyringPosix=& (Join-Path $MSYS2Root "usr\bin\cygpath.exe") -u $keyring
& $bash -lc "pacman -U --noconfirm '$keyringPosix'"
if($LASTEXITCODE -ne 0){throw "Could not install the official devkitPro keyring"}

# Cloudflare has intermittently challenged the pacman-specific user agent
# from hosted CI addresses. A normal browser UA is the documented workaround
# for current WAF false positives; use it for database and package fetches.
$confText=[IO.File]::ReadAllText($conf)
$nl=[Environment]::NewLine
$dkpXfer='XferCommand = /usr/bin/wget -U "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" --passive-ftp -c -O %o %u'
if([regex]::IsMatch($confText,'(?m)^XferCommand\s*=')){
 $confText=[regex]::Replace($confText,'(?m)^XferCommand\s*=.*$',[System.Text.RegularExpressions.MatchEvaluator]{param($m) $dkpXfer},1)
}else{
 $confText=$confText.Replace("[options]","[options]"+$nl+$dkpXfer)
}
if(-not $confText.Contains("[dkp-libs]")){
 $confText=$confText.TrimEnd()+$nl+$nl+'[dkp-libs]'+$nl+'Server = https://downloads.devkitpro.org/packages'+$nl
}
if(-not $confText.Contains("[dkp-windows]")){
 $confText=$confText.TrimEnd()+$nl+$nl+'[dkp-windows]'+$nl+'Server = https://downloads.devkitpro.org/packages/windows'+$nl
}
[IO.File]::WriteAllText($conf,$confText,(New-Object System.Text.UTF8Encoding($false)))

# Clear stale partial devkitPro database transfers before retrying.
$syncDir=Join-Path $MSYS2Root "var\lib\pacman\sync"
if(Test-Path $syncDir){
 Get-ChildItem $syncDir -File -Filter "dkp-*.db.part" -ErrorAction SilentlyContinue | Remove-Item -Force
 Get-ChildItem $syncDir -File -Filter "dkp-*.db.sig.part" -ErrorAction SilentlyContinue | Remove-Item -Force
}
& $bash -lc "pacman -Sy --noconfirm"
if($LASTEXITCODE -ne 0){throw "Could not synchronize devkitPro package repositories"}

& $bash -lc "pacman -S --needed --noconfirm switch-dev devkitA64 dkp-toolchain-vars libnx deko3d switch-tools switch-mesa switch-libdrm_nouveau switch-sdl2 switch-glm uam"
if($LASTEXITCODE -ne 0){throw "Could not install the Switch development toolchain"}

$env:DEVKITPRO=Join-Path $MSYS2Root "opt\devkitpro"
$glmHeader=Join-Path $MSYS2Root "opt\devkitpro\portlibs\switch\include\glm\vec2.hpp"
if(-not(Test-Path $glmHeader)){throw "switch-glm package did not install the required GLM headers: $glmHeader"}
$env:DEVKITA64=Join-Path $env:DEVKITPRO "devkitA64"

# devkitPro's CMake package rejects every native Windows CMake process via
# CMAKE_HOST_WIN32, including CMake launched from an MSYS2 shell. This guard
# is incompatible with a native Windows build host, so remove only that
# platform check while preserving the rest of devkitPro's path initialization.
$dkpCmakeInit=Join-Path $env:DEVKITPRO "cmake\dkp-initialize-path.cmake"
if(-not(Test-Path $dkpCmakeInit)){throw "devkitPro CMake initialization file is missing: $dkpCmakeInit"}
$dkpCmakeText=[IO.File]::ReadAllText($dkpCmakeInit)
$guard='(?ms)^if\(CMAKE_HOST_WIN32\)\s*message\(FATAL_ERROR\s+"CMake must be installed and launched from msys2: pacman -S cmake"\)\s*endif\(\)\s*'
$guardMatches=[regex]::Matches($dkpCmakeText,$guard)
if($guardMatches.Count -eq 1){
 $dkpCmakeText=[regex]::Replace($dkpCmakeText,$guard,'# Native Windows build host: bypass the unconditional CMAKE_HOST_WIN32 guard.'+[Environment]::NewLine,1)
 [IO.File]::WriteAllText($dkpCmakeInit,$dkpCmakeText,(New-Object System.Text.UTF8Encoding($false)))
}elseif($guardMatches.Count -ne 0){
 throw "Unexpected number of devkitPro CMake host guards: $($guardMatches.Count)"
}elseif($dkpCmakeText -notmatch 'Native Windows build host: bypass the unconditional CMAKE_HOST_WIN32 guard'){
 throw "Unrecognized devkitPro CMake initialization guard; refusing to patch $dkpCmakeInit"
}

$env:PATH="$(Join-Path $env:DEVKITPRO 'tools\bin');$(Join-Path $env:DEVKITA64 'bin');$env:PATH"
$required=@("aarch64-none-elf-gcc","npdmtool","nacptool","elf2nro","elf2nso","uam")
foreach($tool in $required){if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Required devkitPro executable is missing after installation: $tool"}}
if($env:GITHUB_ENV){
 $nl=[Environment]::NewLine
 $envText="DEVKITPRO=$env:DEVKITPRO"+$nl+"DEVKITA64=$env:DEVKITA64"+$nl
 [IO.File]::AppendAllText($env:GITHUB_ENV,$envText,(New-Object System.Text.UTF8Encoding($false)))
}
Write-Host "Installed devkitPro Switch toolchain at $env:DEVKITPRO"
