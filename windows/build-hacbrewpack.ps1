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
foreach($tool in @("git","make","gcc","curl","tar","sha256sum","nm")) {
 if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Required UCRT64 tool missing: $tool"}
}
New-Item -ItemType Directory -Force $bin | Out-Null
if(-not(Test-Path (Join-Path $src ".git"))){git clone https://github.com/gayhearts/hacBrewPack.git $src}
git -C $src fetch --quiet origin $commit
git -C $src checkout --quiet --detach $commit
if((git -C $src rev-parse HEAD).Trim() -ne $commit){throw "hacBrewPack source revision mismatch"}
$tar=Join-Path (Split-Path $mbed) "mbedtls-$version.tar.gz"
if(-not(Test-Path $tar)){
 curl.exe -fL "https://api.github.com/repos/Mbed-TLS/mbedtls/tarball/v$version" -o $tar
}
 $actual=(sha256sum $tar).Split(" ")[0].Trim()
if($actual -ne $sha){throw "Mbed TLS archive SHA-256 mismatch: expected $sha, got $actual"}
if(Test-Path $mbed){Remove-Item -Recurse -Force $mbed}
New-Item -ItemType Directory -Force $mbed | Out-Null
tar -xzf $tar -C $mbed --strip-components=1
$config=Join-Path $mbed "include\mbedtls\config.h"
$c=Get-Content $config -Raw
$c=$c.Replace("//#define MBEDTLS_CMAC_C","#define MBEDTLS_CMAC_C").Replace("//#define MBEDTLS_CHECK_PARAMS","#define MBEDTLS_CHECK_PARAMS")
$c=$c.Replace("//#define MBEDTLS_PARAM_FAILED( cond ) assert( cond )","#define MBEDTLS_PARAM_FAILED( cond ) ((void) 0)")
[IO.File]::WriteAllText($config,$c,(New-Object System.Text.UTF8Encoding($false)))
if(-not(Test-Path (Join-Path $src "src\config.mk"))){Copy-Item (Join-Path $src "src\config.mk.template") (Join-Path $src "src\config.mk")}
make -C $mbed -j$env:NUMBER_OF_PROCESSORS lib
if($LASTEXITCODE -ne 0){throw "Mbed TLS build failed"}
Push-Location (Join-Path $src "src")
try {
 Remove-Item *.o,hacbrewpack.exe -ErrorAction SilentlyContinue
 make -j$env:NUMBER_OF_PROCESSORS hacbrewpack "INCLUDE=-I $mbed/include" "LIBDIR=$mbed/library"
 if($LASTEXITCODE -ne 0){throw "hacBrewPack build failed"}
 if(-not(Test-Path "hacbrewpack.exe")){throw "Expected native hacbrewpack.exe was not produced"}
 Copy-Item "hacbrewpack.exe" (Join-Path $bin "hacbrewpack.exe") -Force
} finally {Pop-Location}
Set-Content (Join-Path $bin "hacbrewpack.exe.commit") $commit
Set-Content (Join-Path $bin "hacbrewpack.exe.mbedtls") $version
