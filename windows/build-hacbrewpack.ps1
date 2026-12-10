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
 curl.exe -fL "https://github.com/Mbed-TLS/mbedtls/archive/refs/tags/v$version.tar.gz" -o $tar
}
 $actual=(Get-FileHash -Algorithm SHA256 -LiteralPath $tar).Hash.ToLowerInvariant()
if($actual -ne $sha){throw "Mbed TLS archive SHA-256 mismatch: expected $sha, got $actual"}
if(Test-Path $mbed){Remove-Item -Recurse -Force $mbed}
New-Item -ItemType Directory -Force $mbed | Out-Null
tar -xzf $tar -C $mbed --strip-components=1
$config=Join-Path $mbed "include\mbedtls\config.h"
$c=Get-Content $config -Raw
$cmacMarker="//#define MBEDTLS_CMAC_C"
$checkMarker="//#define MBEDTLS_CHECK_PARAMS"
if(-not $c.Contains($cmacMarker) -or -not $c.Contains($checkMarker)){throw "Pinned Mbed TLS config markers changed"}
$c=$c.Replace($cmacMarker,"#define MBEDTLS_CMAC_C").Replace($checkMarker,"#define MBEDTLS_CHECK_PARAMS")
$paramPrefix="//#define MBEDTLS_PARAM_FAILED( cond )"
$paramLine=$null
foreach($line in ($c -split [char]10)){
 if($line.StartsWith($paramPrefix)){ $paramLine=$line; break }
}
if(-not $paramLine -or -not $paramLine.Contains("assert( cond )")){throw "Pinned Mbed TLS config.h parameter-hook line changed"}
$c=$c.Replace($paramLine,"#define MBEDTLS_PARAM_FAILED( cond ) ((void) 0)")
[IO.File]::WriteAllText($config,$c,(New-Object System.Text.UTF8Encoding($false)))
foreach($option in @("MBEDTLS_CMAC_C","MBEDTLS_CHECK_PARAMS","MBEDTLS_CIPHER_MODE_XTS","MBEDTLS_CIPHER_MODE_CTR","MBEDTLS_PKCS1_V21")){
 if(-not $c.Contains("#define $option")){throw "Mbed TLS config did not enable $option"}
}
$expectedParam="#define MBEDTLS_PARAM_FAILED( cond ) ((void) 0)"
if(-not $c.Contains($expectedParam)){throw "Mbed TLS parameter failure hook was not configured"}
if(-not(Test-Path (Join-Path $src "src\config.mk"))){Copy-Item (Join-Path $src "src\config.mk.template") (Join-Path $src "src\config.mk")}
make -C $mbed -j$env:NUMBER_OF_PROCESSORS lib
if($LASTEXITCODE -ne 0){throw "Mbed TLS build failed"}
Push-Location (Join-Path $src "src")
try {
 Remove-Item *.o,hacbrewpack.exe -ErrorAction SilentlyContinue
 make -j$env:NUMBER_OF_PROCESSORS hacbrewpack "INCLUDE=-I $mbed/include" "LIBDIR=$mbed/library"
 if($LASTEXITCODE -ne 0){throw "hacBrewPack build failed"}
 if(-not(Test-Path "hacbrewpack.exe")){throw "Expected native hacbrewpack.exe was not produced"}
 $syms=(& nm "hacbrewpack.exe" 2>&1 | Out-String)
 if(-not $syms.Contains("mbedtls_platform_zeroize") -or $syms.Contains("mbedtls_gf128mul_x_ble")){throw "hacbrewpack is not linked against the pinned Mbed TLS $version build"}
 Copy-Item "hacbrewpack.exe" (Join-Path $bin "hacbrewpack.exe") -Force
} finally {Pop-Location}
Set-Content (Join-Path $bin "hacbrewpack.exe.commit") $commit
Set-Content (Join-Path $bin "hacbrewpack.exe.mbedtls") $version
){throw "Mbed TLS parameter failure hook was not configured"}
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

if([regex]::Matches($c,$paramPattern).Count -ne 1){throw "Pinned Mbed TLS config.h parameter-hook line changed"}
$c=[regex]::Replace($c,$paramPattern,'#define MBEDTLS_PARAM_FAILED( cond ) ((void) 0)')
[IO.File]::WriteAllText($config,$c,(New-Object System.Text.UTF8Encoding($false)))
foreach($option in @("MBEDTLS_CMAC_C","MBEDTLS_CHECK_PARAMS","MBEDTLS_CIPHER_MODE_XTS","MBEDTLS_CIPHER_MODE_CTR","MBEDTLS_PKCS1_V21")){
 if($c -notmatch "(?m)^#define $option$"){throw "Mbed TLS config did not enable $option"}
}
if($c -notmatch '(?m)^#define MBEDTLS_PARAM_FAILED\( cond \) \(\(void\) 0\)$'){throw "Mbed TLS parameter failure hook was not configured"}
if(-not(Test-Path (Join-Path $src "src\config.mk"))){Copy-Item (Join-Path $src "src\config.mk.template") (Join-Path $src "src\config.mk")}
make -C $mbed -j$env:NUMBER_OF_PROCESSORS lib
if($LASTEXITCODE -ne 0){throw "Mbed TLS build failed"}
Push-Location (Join-Path $src "src")
try {
 Remove-Item *.o,hacbrewpack.exe -ErrorAction SilentlyContinue
 make -j$env:NUMBER_OF_PROCESSORS hacbrewpack "INCLUDE=-I $mbed/include" "LIBDIR=$mbed/library"
 if($LASTEXITCODE -ne 0){throw "hacBrewPack build failed"}
 if(-not(Test-Path "hacbrewpack.exe")){throw "Expected native hacbrewpack.exe was not produced"}
 $syms=(& nm "hacbrewpack.exe" 2>&1 | Out-String)
 if(-not $syms.Contains("mbedtls_platform_zeroize") -or $syms.Contains("mbedtls_gf128mul_x_ble")){throw "hacbrewpack is not linked against the pinned Mbed TLS $version build"}
 Copy-Item "hacbrewpack.exe" (Join-Path $bin "hacbrewpack.exe") -Force
} finally {Pop-Location}
Set-Content (Join-Path $bin "hacbrewpack.exe.commit") $commit
Set-Content (Join-Path $bin "hacbrewpack.exe.mbedtls") $version
){throw "Mbed TLS parameter failure hook was not configured"}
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
