[CmdletBinding()]
param(
 [string]$SourceRoot=(Join-Path $PSScriptRoot "..\work\Ounce2NX"),
 [string]$Output=(Join-Path $PSScriptRoot "..\dist"),
 [string]$MSYS2Root=$env:MSYS2_ROOT
)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
if(-not $MSYS2Root){throw "Set MSYS2_ROOT; FFmpeg must be built from source with the UCRT64 toolchain."}
$root=(Resolve-Path $SourceRoot).Path
$version="8.0.4"
$vpxCommit="d168454ecd099805c675d4a98c66f4891373302a"
$archive=Join-Path $root "external\ffmpeg-$version.tar.xz"
$signature="$archive.asc"
$key=Join-Path $env:TEMP "ffmpeg-devel.asc"
$gpg=Join-Path $MSYS2Root "usr\bin\gpg.exe"
$bash=Join-Path $MSYS2Root "usr\bin\bash.exe"
$cygpath=Join-Path $MSYS2Root "usr\bin\cygpath.exe"
foreach($p in @($gpg,$bash,$cygpath)){if(-not(Test-Path $p)){throw "Required MSYS2 tool missing: $p"}}
New-Item -ItemType Directory -Force (Split-Path $archive) | Out-Null
if(-not(Test-Path $archive)){Invoke-WebRequest "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz" -OutFile $archive}
if(-not(Test-Path $signature)){Invoke-WebRequest "https://ffmpeg.org/releases/ffmpeg-$version.tar.xz.asc" -OutFile $signature}
Invoke-WebRequest "https://ffmpeg.org/ffmpeg-devel.asc" -OutFile $key
$gnupgHome=Join-Path $env:TEMP "o2n-ffmpeg-gnupg"
New-Item -ItemType Directory -Force $gnupgHome | Out-Null
# MSYS2's GPG expects POSIX paths. Passing PowerShell's native Windows paths
# makes GPG prepend its current directory and fail to create the keyring.
$gnupgHomePosix=& $cygpath -u $gnupgHome
$keyPosix=& $cygpath -u $key
$signaturePosix=& $cygpath -u $signature
$archivePosix=& $cygpath -u $archive
& $gpg --homedir $gnupgHomePosix --batch --import $keyPosix | Out-Null
if($LASTEXITCODE -ne 0){throw "Could not import the official FFmpeg signing key"}
$fingerprints=@(& $gpg --homedir $gnupgHomePosix --batch --with-colons --fingerprint 2>$null | Where-Object {$_ -like "fpr:*"} | ForEach-Object {($_ -split ":")[9]})
if($fingerprints -notcontains "FCF986EA15E6E293A5644F10B4322F04D67658D8"){throw "The imported FFmpeg signing key fingerprint is not the pinned official key"}
& $gpg --homedir $gnupgHomePosix --batch --verify $signaturePosix $archivePosix
if($LASTEXITCODE -ne 0){throw "FFmpeg source signature verification failed"}
Copy-Item $key (Join-Path $root "external\ffmpeg-devel.asc") -Force
$env:MSYS2_ROOT=$MSYS2Root
$env:MSYSTEM="UCRT64"
$env:CHERE_INVOKING="1"
$env:PATH="$(Join-Path $MSYS2Root 'ucrt64\bin');$(Join-Path $MSYS2Root 'usr\bin');$env:PATH"
$script=& $cygpath -u (Join-Path $PSScriptRoot "build-ffmpeg.sh")
$rootPosix=& $cygpath -u $root
& $bash -lc "'$script' '$rootPosix'"
if($LASTEXITCODE -ne 0){throw "LGPL FFmpeg source build failed"}
$vpxSource=Join-Path $root "external\libvpx-src"
if((git -C $vpxSource rev-parse HEAD).Trim() -ne $vpxCommit){throw "libvpx source pin mismatch after build"}
$outDir=[IO.Path]::GetFullPath($Output)
New-Item -ItemType Directory -Force $outDir | Out-Null
$sourceDir=Join-Path $env:TEMP "o2n-ffmpeg-corresponding-source"
if(Test-Path $sourceDir){Remove-Item -Recurse -Force $sourceDir}
New-Item -ItemType Directory -Force $sourceDir | Out-Null
Copy-Item $archive $sourceDir
Copy-Item $signature $sourceDir
Copy-Item $key (Join-Path $sourceDir "ffmpeg-devel.asc")
$libvpxArchive=Join-Path $sourceDir "libvpx-$vpxCommit.tar.gz"
git -C $vpxSource archive --format=tar.gz --prefix="libvpx-$vpxCommit/" --output=$libvpxArchive $vpxCommit
if($LASTEXITCODE -ne 0){throw "Could not archive pinned libvpx source"}
Copy-Item (Join-Path $PSScriptRoot "build-ffmpeg.sh") $sourceDir
$config=@"
FFmpeg: $version
FFmpeg source signature: verified against FCF986EA15E6E293A5644F10B4322F04D67658D8
libvpx commit: $vpxCommit
Target: x86_64-windows, MSYS2 UCRT64 MinGW
FFmpeg configure:
  --target-os=mingw32 --arch=x86_64 --cc=gcc --cxx=g++ --ar=ar --ranlib=ranlib --nm=nm
  --pkg-config=pkg-config --pkg-config-flags=--static
  --disable-autodetect --enable-libvpx --enable-static --disable-shared
  --disable-debug --disable-doc --disable-ffplay --enable-ffmpeg --enable-ffprobe
  --extra-cflags=-I<PREFIX>/include --extra-ldflags=-L<PREFIX>/lib
libvpx configure:
  --target=x86_64-win64-gcc --disable-examples --disable-unit-tests
  --enable-vp9-highbitdepth --enable-static --disable-shared --as=yasm
The build deliberately does not enable GPL or nonfree FFmpeg components.
The exact source archives, signature, public key, and build script are included.
"@
[IO.File]::WriteAllText((Join-Path $sourceDir "build-configuration.txt"),$config,(New-Object System.Text.UTF8Encoding($false)))
$readme="Corresponding source for the bundled FFmpeg 8.0.4 and statically linked libvpx. FFmpeg source is distributed under LGPL-2.1-or-later; libvpx is BSD-3-Clause. The FFmpeg release signature and official signing key are included. Rebuild with build-ffmpeg.sh using MSYS2 UCRT64, GNU make, GCC, yasm, pkg-config and tar. The build explicitly leaves GPL and nonfree components disabled. To rebuild from this archive, create a working source tree and its external folder, copy ffmpeg-8.0.4.tar.xz, ffmpeg-8.0.4.tar.xz.asc, ffmpeg-devel.asc and libvpx-d168454ecd099805c675d4a98c66f4891373302a.tar.gz into external, then run build-ffmpeg.sh with the working tree path."
[IO.File]::WriteAllText((Join-Path $sourceDir "README.txt"),$readme,(New-Object System.Text.UTF8Encoding($false)))
$sourceZip=Join-Path $outDir "ffmpeg-source-$version-libvpx-1.15.2.zip"
if(Test-Path $sourceZip){Remove-Item $sourceZip}
Compress-Archive -Path (Join-Path $sourceDir "*") -DestinationPath $sourceZip -CompressionLevel Optimal
Remove-Item -Recurse -Force $sourceDir
Write-Host "Built LGPL FFmpeg $version and packaged corresponding FFmpeg/libvpx sources at $sourceZip"
