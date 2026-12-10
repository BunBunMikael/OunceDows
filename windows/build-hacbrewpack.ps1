[CmdletBinding()]
param([string]$SourceRoot = (Join-Path $PSScriptRoot "..\work\Ounce2NX"))
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$src=Join-Path $SourceRoot "external\hacBrewPack-src"
$mbed=Join-Path $SourceRoot "external\mbedtls-src"
$bin=Join-Path $SourceRoot "external\bin"
$commit="1a5f378c1b5747c603f4a50a4a97d86cc7c05fd4"
$version="2.16.12"
$sha="294871ab1864a65d0b74325e9219d5bcd6e91c34a3c59270c357bb9ae4d5c393"
foreach($tool in @("git","make","gcc","tar","nm")){
 if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Required UCRT64 tool missing: $tool"}
}
if(-not(Get-Command curl.exe -ErrorAction SilentlyContinue)){throw "Required curl.exe is missing"}
New-Item -ItemType Directory -Force $bin | Out-Null
if(-not(Test-Path (Join-Path $src ".git"))){git clone https://github.com/gayhearts/hacBrewPack.git $src}
git -C $src fetch --quiet origin $commit
git -C $src checkout --quiet --detach $commit
if((git -C $src rev-parse HEAD).Trim() -ne $commit){throw "hacBrewPack source revision mismatch"}
$tar=Join-Path (Split-Path $mbed) "mbedtls-$version.tar.gz"
if(-not(Test-Path $tar)){
 curl.exe -fL "https://github.com/Mbed-TLS/mbedtls/archive/refs/tags/v$version.tar.gz" -o $tar
 if($LASTEXITCODE -ne 0){throw "Mbed TLS source download failed"}
}
$actual=(Get-FileHash -Algorithm SHA256 -LiteralPath $tar).Hash.ToLowerInvariant()
if($actual -ne $sha){throw "Mbed TLS archive SHA-256 mismatch: expected $sha, got $actual"}
if(Test-Path $mbed){Remove-Item -Recurse -Force $mbed}
New-Item -ItemType Directory -Force $mbed | Out-Null
# MSYS2 tar cannot interpret native drive-letter paths (for example D:\\a\\...). Convert both paths to POSIX form before invoking it.
$cygpath=Join-Path $env:MSYS2_ROOT "usr\\bin\\cygpath.exe"
if(-not(Test-Path $cygpath)){throw "MSYS2 cygpath.exe is missing"}
$tarPosix=(& $cygpath -u $tar).Trim()
$mbedPosix=(& $cygpath -u $mbed).Trim()
if($LASTEXITCODE -ne 0 -or -not $tarPosix -or -not $mbedPosix){throw "Could not convert Mbed TLS paths for MSYS2"}
& tar -xzf $tarPosix -C $mbedPosix --strip-components=1
if($LASTEXITCODE -ne 0){throw "Mbed TLS source extraction failed"}
$config=Join-Path $mbed "include\mbedtls\config.h"
if(-not(Test-Path -LiteralPath $config)){throw "Mbed TLS extraction did not create include/mbedtls/config.h at $mbed"}
$c=Get-Content $config -Raw
$cmacMarker="//#define MBEDTLS_CMAC_C"
$checkMarker="//#define MBEDTLS_CHECK_PARAMS"
if(-not ($c.Contains($cmacMarker)) -or -not ($c.Contains($checkMarker))){throw "Pinned Mbed TLS config markers changed"}
$c=$c.Replace($cmacMarker,"#define MBEDTLS_CMAC_C").Replace($checkMarker,"#define MBEDTLS_CHECK_PARAMS")
$paramPrefix="//#define MBEDTLS_PARAM_FAILED( cond )"
$paramLine=$null
foreach($line in ($c -split [char]10)){
 if($line.StartsWith($paramPrefix)){ $paramLine=$line; break }
}
if($null -eq $paramLine -or -not ($paramLine.Contains("assert( cond )"))){throw "Pinned Mbed TLS config.h parameter-hook line changed"}
$c=$c.Replace($paramLine,"#define MBEDTLS_PARAM_FAILED( cond ) ((void) 0)")
[IO.File]::WriteAllText($config,$c,(New-Object System.Text.UTF8Encoding($false)))
foreach($option in @("MBEDTLS_CMAC_C","MBEDTLS_CHECK_PARAMS","MBEDTLS_CIPHER_MODE_XTS","MBEDTLS_CIPHER_MODE_CTR","MBEDTLS_PKCS1_V21")){
 if(-not ($c.Contains("#define $option"))){throw "Mbed TLS config did not enable $option"}
}
$expectedParam="#define MBEDTLS_PARAM_FAILED( cond ) ((void) 0)"
if(-not ($c.Contains($expectedParam))){throw "Mbed TLS parameter failure hook was not configured"}
$configMk=Join-Path $src "src\config.mk"
if(-not(Test-Path $configMk)){Copy-Item (Join-Path $src "src\config.mk.template") $configMk}
$jobs=[Math]::Max(1,[Math]::Min(8,[Environment]::ProcessorCount))
# Run MSYS2 make inside its own Bash environment. This prevents PowerShell/native-argument path rewriting.
$bash=Join-Path $env:MSYS2_ROOT "usr\bin\bash.exe"
if(-not(Test-Path $bash)){throw "MSYS2 bash.exe is missing"}
& $bash -lc "cd '$mbedPosix' && make -j$jobs lib"
if($LASTEXITCODE -ne 0){throw "Mbed TLS build failed"}
Push-Location (Join-Path $src "src")
try {
 Remove-Item *.o,hacbrewpack.exe -ErrorAction SilentlyContinue
 $srcPosix=(& $cygpath -u (Join-Path $src "src")).Trim()
 if($LASTEXITCODE -ne 0 -or -not $srcPosix){throw "Could not convert hacBrewPack source path for MSYS2"}
 $mbedLibPosix="$mbedPosix/library"
 foreach($lib in @("libmbedtls.a","libmbedx509.a","libmbedcrypto.a")){
  if(-not(Test-Path (Join-Path $mbed "library\$lib"))){throw "Pinned Mbed TLS static library is missing: $lib"}
 }
 # Use absolute archive paths so MSYS2 cannot accidentally resolve an unrelated
 # system-wide Mbed TLS import library before the pinned 2.16.12 build.
 & $bash -lc "cd '$srcPosix' && make -j$jobs hacbrewpack INCLUDE=-I$mbedPosix/include LIBDIR=$mbedLibPosix LDFLAGS='$mbedLibPosix/libmbedtls.a $mbedLibPosix/libmbedx509.a $mbedLibPosix/libmbedcrypto.a'"
 if($LASTEXITCODE -ne 0){throw "hacBrewPack build failed"}
 if(-not(Test-Path "hacbrewpack.exe")){throw "Expected native hacbrewpack.exe was not produced"}
 $definedSymbols=(& nm -g --defined-only "hacbrewpack.exe" 2>&1 | Out-String)
 if($LASTEXITCODE -ne 0){throw "Could not inspect hacbrewpack link symbols"}
 # MinGW nm output may be wrapped/ANSI-decorated by the hosted PowerShell
 # runner. Match symbol names independently of address/column formatting.
 if($definedSymbols -notmatch '(?m)mbedtls_platform_zeroize'){
  throw "hacbrewpack is missing the Mbed TLS zeroization symbol"
 }
 if($definedSymbols -match '(?m)mbedtls_gf128mul_x_ble'){
  throw "hacbrewpack unexpectedly contains the non-pinned Mbed TLS GF(2^128) implementation"
 }
 Copy-Item "hacbrewpack.exe" (Join-Path $bin "hacbrewpack.exe") -Force
} finally {Pop-Location}
Set-Content (Join-Path $bin "hacbrewpack.exe.commit") $commit
Set-Content (Join-Path $bin "hacbrewpack.exe.mbedtls") $version
