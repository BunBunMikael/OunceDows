[CmdletBinding()]
param(
 [string]$Source=(Join-Path $PSScriptRoot "..\work\Ounce2NX"),
 [string]$Output=(Join-Path $PSScriptRoot "..\dist"),
 [string]$MSYS2Root=$env:MSYS2_ROOT,
 [string]$ToolkitZip=(Join-Path $Output "ounce2nx-toolkit-windows-x86_64.zip")
)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
if(-not $MSYS2Root){throw "Set MSYS2_ROOT to the MSYS2 installation root; its UCRT64 compiler and objdump are required."}
$MSYS2Root=(Resolve-Path $MSYS2Root).Path
if(-not(Test-Path (Join-Path $MSYS2Root "ucrt64\bin\objdump.exe"))){throw "MSYS2 UCRT64 objdump.exe is missing."}
$env:MSYS2_ROOT=$MSYS2Root
$env:MSYSTEM="UCRT64"
$env:CHERE_INVOKING="1"
$env:PATH="$MSYS2Root\ucrt64\bin;$MSYS2Root\usr\bin;$env:PATH"
foreach($tool in @("gcc","g++","windres","cmake","ninja")){
 if(-not(Get-Command $tool -ErrorAction SilentlyContinue)){throw "Missing MSYS2 UCRT64 build tool: $tool"}
}
$Source=(Resolve-Path $Source).Path
# Resolve output and payload paths before Push-Location changes the working directory.
$Output=[IO.Path]::GetFullPath($Output)
$ToolkitZip=[IO.Path]::GetFullPath($ToolkitZip)
New-Item -ItemType Directory -Force $Output | Out-Null
& (Join-Path $PSScriptRoot "apply-upstream-patches.ps1") -SourceRoot $Source
if($? -eq $false){throw "Upstream Windows patching failed"}
& (Join-Path $PSScriptRoot "prepare-ffmpeg.ps1") -SourceRoot $Source -Output $Output -MSYS2Root $MSYS2Root
if($? -eq $false){throw "FFmpeg staging failed"}
Push-Location $Source
try {
 foreach($script in @("fetch-borealis.sh","fetch-pfd.sh","fetch-fonts.sh")){
  bash -lc "./scripts/$script"
  if($LASTEXITCODE -ne 0){throw "$script failed"}
 }
 & (Join-Path $PSScriptRoot "prepare-borealis.ps1") -SourceRoot $Source
 if($? -eq $false){throw "Borealis dependency checkout failed"}
 cmake -S src/gui -B build/gui -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=gcc -DCMAKE_CXX_COMPILER=g++ -DCMAKE_RC_COMPILER=windres -DO2N_GUI_SYSTEM_SDL2=OFF -DSDL_AUDIO=OFF
 if($LASTEXITCODE -ne 0){throw "GUI CMake configuration failed"}
 ninja -C build/gui ounce2nx-gui
 if($LASTEXITCODE -ne 0){throw "GUI build failed"}
 $stage=Join-Path $Output "Ounce2NX-Windows-x64"
 if(Test-Path $stage){Remove-Item -Recurse -Force $stage}
 New-Item -ItemType Directory -Force $stage | Out-Null
 # Mirror the upstream AppImage layout: executable/resources under bin/,
 # with share/ beside bin/ so payloadDir() resolves the first-run payload.
 $bin=Join-Path $stage "bin"
 New-Item -ItemType Directory -Force $bin | Out-Null
 Copy-Item build\gui\ounce2nx-gui.exe $bin
 Copy-Item build\gui\resources (Join-Path $bin "resources") -Recurse
 Copy-Item build\gui\engine (Join-Path $bin "engine") -Recurse
 Copy-Item tools\engine\o2n_engine.py (Join-Path $bin "engine\o2n_engine.py")
 Copy-Item docs (Join-Path $stage "docs") -Recurse
 Copy-Item LICENSE (Join-Path $stage "LICENSE")
 Copy-Item docs\licences.md (Join-Path $stage "THIRD-PARTY-LICENSES.md")
 # The GUI first-run bootstrap consumes the same payload contract as upstream's AppImage.
 if(-not(Test-Path $ToolkitZip)){throw "Build the Windows toolkit first; missing $ToolkitZip"}
 $payload=Join-Path $stage "share\ounce2nx\payload"
 New-Item -ItemType Directory -Force $payload | Out-Null
 $pythonSource=Join-Path $Source "external\python"
 if(-not(Test-Path (Join-Path $pythonSource "python.exe"))){throw "Bundled Python runtime is missing; run prepare-python-runtime.ps1 first"}
 Copy-Item $pythonSource (Join-Path $payload "python") -Recurse
 $ffmpegSource=Join-Path $Source "external\ffmpeg"
 if(-not(Test-Path (Join-Path $ffmpegSource "bin\ffmpeg.exe"))){throw "Bundled FFmpeg missing"}
 Copy-Item $ffmpegSource (Join-Path $payload "ffmpeg") -Recurse
 $ffmpegSourceZip=Get-ChildItem $Output -Filter "ffmpeg-source-8.0.4-libvpx-1.15.2.zip" | Select-Object -First 1
 if(-not $ffmpegSourceZip){throw "Corresponding LGPL FFmpeg/libvpx source archive is missing"}
 Copy-Item $ffmpegSourceZip.FullName $payload
 Copy-Item $ToolkitZip $payload
 $hbp=Get-ChildItem $Output -Filter "hacbrewpack-source-*.zip" | Select-Object -First 1
 if(-not $hbp){throw "GPL-compliant hacBrewPack source archive is missing from $Output"}
 Copy-Item $hbp.FullName $payload
 $commit=(git -C $Source rev-parse HEAD).Trim()
 $sourceZip=Join-Path $payload "source.zip"
 git -C $Source archive --format=zip --prefix="Ounce2NX-$commit/" --output=$sourceZip $commit
 if($LASTEXITCODE -ne 0){throw "Could not archive pinned upstream source"}
 $toolkitName=(Split-Path $ToolkitZip -Leaf)
 $hbpName=(Split-Path $hbp.FullName -Leaf)
 $sha={param($p)(Get-FileHash $p -Algorithm SHA256).Hash.ToLower()}
 $ffmpegSourceName=(Split-Path $ffmpegSourceZip.FullName -Leaf)
 $doc=@{owner="traumzip";repo="Ounce2NX";ref=$commit;commit=$commit;python="cpython-3.13.17-windows-x86_64";source="source.zip";source_sha256=(& $sha $sourceZip);toolkit=$toolkitName;toolkit_sha256=(& $sha (Join-Path $payload $toolkitName));hacbrewpack_source=$hbpName;hacbrewpack_source_sha256=(& $sha (Join-Path $payload $hbpName));ffmpeg_source=$ffmpegSourceName;ffmpeg_source_sha256=(& $sha (Join-Path $payload $ffmpegSourceName))}
 [IO.File]::WriteAllText((Join-Path $payload "payload.json"),($doc | ConvertTo-Json -Depth 5),(New-Object System.Text.UTF8Encoding($false)))
 $required=@(
  (Join-Path $bin "ounce2nx-gui.exe"),
  (Join-Path $bin "engine\o2n_fetch.py"),
  (Join-Path $bin "engine\o2n_engine.py"),
  (Join-Path $payload "payload.json"),
  (Join-Path $payload "python\python.exe"),
  (Join-Path $payload "ffmpeg\bin\ffmpeg.exe"),
  (Join-Path $payload $toolkitName),
  (Join-Path $payload $hbpName),
  (Join-Path $payload $ffmpegSourceName)
 )
 foreach($file in $required){if(-not(Test-Path $file)){throw "Final desktop payload is incomplete: $file"}}
 $auditArgs=@("--root",$stage,"--objdump",(Join-Path $MSYS2Root "ucrt64\bin\objdump.exe"),"--search",(Join-Path $MSYS2Root "ucrt64\bin"),"--search",(Join-Path $MSYS2Root "mingw64\bin"),"--search",(Join-Path $env:SystemRoot "System32"),"--manifest",(Join-Path $Output "pe-dependencies-desktop.json"))
 if($env:VCToolsRedistDir){$crt=Join-Path $env:VCToolsRedistDir "x64\Microsoft.VC143.CRT";if(Test-Path $crt){$auditArgs+=@("--search",$crt)}}
 python (Join-Path $PSScriptRoot "audit-pe-dependencies.py") @auditArgs
 if($LASTEXITCODE -ne 0){throw "GUI PE dependency audit failed"}
 $zip=Join-Path $Output "Ounce2NX-Windows-x64.zip"
 New-Item -ItemType Directory -Force $Output | Out-Null
 if(Test-Path $zip){Remove-Item $zip}
 Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip
 Write-Host "Created $zip"
} finally {Pop-Location}
