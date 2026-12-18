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

# Use fully-qualified paths throughout. PowerShell's provider location and the
# native process working directory can differ when this script is invoked by
# another script, so relative paths can silently target the repository root.
$uam=Join-Path $root "external\uam-src"
$uamParent=Split-Path $uam -Parent
$patchPath=Join-Path $root "tools\shaders\uam\o2n-uam.patch"
$binDir=Join-Path $root "external\bin"
$xlateDir=Join-Path $root "external\xlate"
$commit="5a5afc2bae8b55409ab36ba45be63fcb73f68993"
New-Item -ItemType Directory -Force -Path $uamParent,$binDir | Out-Null
if(-not(Test-Path (Join-Path $uam ".git"))){
 git clone https://github.com/devkitPro/uam $uam
 if($LASTEXITCODE -ne 0){throw "Cloning devkitPro uam failed"}
}
git -C $uam fetch --quiet origin
if($LASTEXITCODE -ne 0){throw "Fetching pinned uam source failed"}
git -C $uam checkout --quiet --force $commit
if($LASTEXITCODE -ne 0){throw "Checking out pinned uam commit failed"}
git -C $uam clean --quiet -fdx -e build
if($LASTEXITCODE -ne 0){throw "Cleaning uam source tree failed"}
git -C $uam apply $patchPath
if($LASTEXITCODE -ne 0){throw "Applying the upstream Ounce2NX uam patch failed"}
$patch=(Get-FileHash $patchPath -Algorithm SHA256).Hash.ToLower()
$uamSource=Join-Path $uam "source"
New-Item -ItemType Directory -Force -Path $uamSource | Out-Null
$header=Join-Path $uamSource "o2n_id.h"
[IO.File]::WriteAllText($header,('#define O2N_UAM_ID "{0}"' -f $patch),(New-Object System.Text.UTF8Encoding($false)))
if(-not(Test-Path (Join-Path $uam "build\build.ninja"))){
 meson setup --buildtype=release (Join-Path $uam "build") $uam
 if($LASTEXITCODE -ne 0){throw "Meson uam configure failed"}
}
ninja -C (Join-Path $uam "build")
if($LASTEXITCODE -ne 0){throw "uam build failed"}
Copy-Item (Join-Path $uam "build\uam.exe") (Join-Path $binDir "o2n-uam.exe") -Force
[IO.File]::WriteAllText((Join-Path $binDir "o2n-uam.exe.stamp"),$patch,(New-Object System.Text.UTF8Encoding($false)))
if($UamOnly){return}
# Ounce2NX 0.1.6 builds the translator identically from any folder: the
# folder's path is mapped to one name (the assembly holds its .pdb's path, and
# the regex generator names types after a hash of its file's path), and source
# link is off (it would write the repository address and commit into the .pdb,
# whose checksum the .dll carries). Mirror upstream's scripts/build-shader-tools.sh.
if($root -match '[,;=]'){throw "The translator build maps the path of $root, which may not hold , ; or ="}
$args=@("publish",(Join-Path $root "tools\shaders\xlate\o2n_xlate.csproj"),"-c","Release","-r","win-x64","--self-contained","true","-o",$xlateDir,"-p:InvariantGlobalization=true","-p:UseAppHost=true","-p:IncludeSourceRevisionInInformationalVersion=false","-p:PathMap=$root=/o2n","-p:EnableSourceLink=false","-p:EmbedUntrackedSources=false","-nodeReuse:false","-p:UseSharedCompilation=false")
dotnet @args
if($LASTEXITCODE -ne 0){throw ".NET win-x64 self-contained publish failed"}
if(-not(Test-Path (Join-Path $xlateDir "coreclr.dll"))){throw "Self-contained .NET runtime missing coreclr.dll"}

# The self-contained publish output omits the SDK's legal notices. Carry the
# official notices from the installed .NET SDK alongside the bundled runtime.
$dotnetExe=(Get-Command dotnet -ErrorAction Stop).Source
$dotnetRoot=Split-Path $dotnetExe -Parent
$licenseSource=Join-Path $dotnetRoot "LICENSE.txt"
$noticesSource=Join-Path $dotnetRoot "ThirdPartyNotices.txt"
if(-not(Test-Path $licenseSource)){throw "Installed .NET SDK LICENSE.txt missing: $licenseSource"}
if(-not(Test-Path $noticesSource)){throw "Installed .NET SDK ThirdPartyNotices.txt missing: $noticesSource"}
$licenseDir=Join-Path $xlateDir "licenses"
New-Item -ItemType Directory -Force -Path $licenseDir | Out-Null
Copy-Item $licenseSource (Join-Path $licenseDir "dotnet-LICENSE.txt") -Force
Copy-Item $noticesSource (Join-Path $licenseDir "dotnet-ThirdPartyNotices.txt") -Force

