[CmdletBinding()]
param(
 [string]$Source=(Join-Path $PSScriptRoot "..\work\Ounce2NX"),
 [string]$Output=(Join-Path $PSScriptRoot "..\dist"),
 [string]$MSYS2Root=$env:MSYS2_ROOT
)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
if(-not(Get-Command cl.exe -ErrorAction SilentlyContinue)){throw "Run from Visual Studio 2022 x64 Native Tools PowerShell (cl.exe required)."}
if(-not(Get-Command cmake -ErrorAction SilentlyContinue) -or -not(Get-Command ninja -ErrorAction SilentlyContinue)){throw "CMake and Ninja are required."}
$Source=(Resolve-Path $Source).Path
$env:PATH="$MSYS2Root\ucrt64\bin;$env:PATH"
Push-Location $Source
try {
 foreach($script in @("fetch-borealis.sh","fetch-pfd.sh","fetch-fonts.sh")){
  bash -lc "./scripts/$script"
  if($LASTEXITCODE -ne 0){throw "$script failed"}
 }
 cmake -S src/gui -B build/gui -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=cl -DCMAKE_CXX_COMPILER=cl
 if($LASTEXITCODE -ne 0){throw "GUI CMake configuration failed"}
 ninja -C build/gui ounce2nx-gui
 if($LASTEXITCODE -ne 0){throw "GUI build failed"}
 $stage=Join-Path $Output "Ounce2NX-Windows-x64"
 if(Test-Path $stage){Remove-Item -Recurse -Force $stage}
 New-Item -ItemType Directory -Force $stage | Out-Null
 Copy-Item build\gui\ounce2nx-gui.exe $stage
 Copy-Item build\gui\resources (Join-Path $stage "resources") -Recurse
 Copy-Item build\gui\engine (Join-Path $stage "engine") -Recurse
 Copy-Item tools\engine\o2n_engine.py (Join-Path $stage "engine\o2n_engine.py")
 Copy-Item docs (Join-Path $stage "docs") -Recurse
 Copy-Item LICENSE (Join-Path $stage "LICENSE")
 Copy-Item docs\licences.md (Join-Path $stage "THIRD-PARTY-LICENSES.md")
 $auditArgs=@("--root",$stage,"--objdump",(Join-Path $MSYS2Root "ucrt64\bin\objdump.exe"),"--search",(Join-Path $MSYS2Root "ucrt64\bin"),"--manifest",(Join-Path $stage "pe-dependencies.json"))
 if($env:VCToolsRedistDir){$crt=Join-Path $env:VCToolsRedistDir "x64\Microsoft.VC143.CRT";if(Test-Path $crt){$auditArgs+=@("--search",$crt)}}
 python (Join-Path $PSScriptRoot "audit-pe-dependencies.py") @auditArgs
 if($LASTEXITCODE -ne 0){throw "GUI PE dependency audit failed"}
 $zip=Join-Path $Output "Ounce2NX-Windows-x64.zip"
 New-Item -ItemType Directory -Force $Output | Out-Null
 if(Test-Path $zip){Remove-Item $zip}
 Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip
 Write-Host "Created $zip"
} finally {Pop-Location}
