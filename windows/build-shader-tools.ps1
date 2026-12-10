[CmdletBinding()]
param([string]$SourceRoot=(Join-Path $PSScriptRoot "..\work\Ounce2NX"),[switch]$UamOnly)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
if(-not $env:MSYS2_ROOT){throw "Set MSYS2_ROOT to the MSYS2 installation used on the build host."}
$root=(Resolve-Path $SourceRoot).Path
$env:PATH="$env:MSYS2_ROOT\ucrt64\bin;$env:MSYS2_ROOT\usr\bin;$env:PATH"
foreach($t in @("git","meson","ninja","g++","bison","flex","python","dotnet")) {
 if(-not(Get-Command $t -ErrorAction SilentlyContinue)){throw "Missing build tool: $t"}
}
python -c "import mako"
if($LASTEXITCODE -ne 0){throw "Install mako into the UCRT64 Python used to build uam."}
$env:O2N_XLATE_SELF_CONTAINED="1"
Push-Location $root
try {
 $uam="external\uam-src"; $commit="5a5afc2bae8b55409ab36ba45be63fcb73f68993"
 if(-not(Test-Path (Join-Path $uam ".git"))){git clone https://github.com/devkitPro/uam $uam}
 git -C $uam fetch --quiet origin
 git -C $uam checkout --quiet --force $commit
 git -C $uam clean --quiet -fdx -e build
 $patchPath=Join-Path $root "tools\shaders\uam\o2n-uam.patch"
 git -C $uam apply $patchPath
 if($LASTEXITCODE -ne 0){throw "Applying the upstream Ounce2NX uam patch failed"}
 $patch=(Get-FileHash tools/shaders/uam/o2n-uam.patch -Algorithm SHA256).Hash.ToLower()
 $uamSource=Join-Path $uam "source"
 New-Item -ItemType Directory -Force -Path $uamSource | Out-Null
 [IO.File]::WriteAllText((Join-Path $uamSource "o2n_id.h"),('#define O2N_UAM_ID "{0}"' -f $patch),(New-Object System.Text.UTF8Encoding($false)))
 if(-not(Test-Path (Join-Path $uam "build\build.ninja"))){
  meson setup --buildtype=release (Join-Path $uam "build") $uam
  if($LASTEXITCODE -ne 0){throw "Meson uam configure failed"}
 }
 ninja -C (Join-Path $uam "build")
 if($LASTEXITCODE -ne 0){throw "uam build failed"}
 New-Item -ItemType Directory -Force external\bin | Out-Null
 Copy-Item (Join-Path $uam "build\uam.exe") external\bin\o2n-uam.exe -Force
 [IO.File]::WriteAllText((Join-Path (Get-Location) "external\bin\o2n-uam.exe.stamp"),$patch,(New-Object System.Text.UTF8Encoding($false)))
 if($UamOnly){return}
 $args=@("publish","tools/shaders/xlate/o2n_xlate.csproj","-c","Release","-r","win-x64","--self-contained","true","-o","external/xlate","-p:InvariantGlobalization=true","-p:UseAppHost=true","-p:IncludeSourceRevisionInInformationalVersion=false","-nodeReuse:false","-p:UseSharedCompilation=false")
 dotnet @args
 if($LASTEXITCODE -ne 0){throw ".NET win-x64 self-contained publish failed"}
 if(-not(Test-Path external\xlate\coreclr.dll)){throw "Self-contained .NET runtime missing coreclr.dll"}
} finally {Pop-Location}
