[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$SourceRoot)
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$Borealis=Join-Path ([IO.Path]::GetFullPath($SourceRoot)) "external\borealis"
if(-not(Test-Path (Join-Path $Borealis ".git"))){throw "Pinned Borealis checkout is missing: $Borealis"}
Push-Location $Borealis
try {
 git submodule sync --recursive
 if($LASTEXITCODE -ne 0){throw "Could not synchronize Borealis submodule URLs"}
 # Initialize the complete dependency graph recorded by this pinned Borealis
 # commit. Do not maintain a hand-picked list of only the currently failing
 # submodule: future upstream submodule additions must be fetched too.
 git submodule update --init --recursive
 if($LASTEXITCODE -ne 0){throw "Could not fetch all recursive Borealis submodules"}
 $status=@(git submodule status --recursive)
 if($LASTEXITCODE -ne 0){throw "Could not inspect Borealis submodule state"}
 foreach($line in $status){
  if($line -match '^[+-U]') {throw "Borealis submodule is incomplete or not at its pinned gitlink commit: $line"}
 }
} finally {Pop-Location}
$required=@(
 (Join-Path $Borealis "library\lib\extern\SDL\CMakeLists.txt"),
 (Join-Path $Borealis "library\lib\extern\glfw\CMakeLists.txt")
)
foreach($path in $required){if(-not(Test-Path $path)){throw "Required Borealis dependency source is missing: $path"}}
Write-Host "Borealis dependency graph is fully initialized and matches its pinned gitlinks."
