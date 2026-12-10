[CmdletBinding()]
param([string]$SourceRoot=(Join-Path $PSScriptRoot "..\work\Ounce2NX"))
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$root=(Resolve-Path $SourceRoot).Path
$pyRoot=Join-Path $root "external\python"
$version="3.13.17"
$zip=Join-Path $env:TEMP "python-$version-embed-amd64.zip"
$url="https://www.python.org/ftp/python/$version/python-$version-embed-amd64.zip"
$sha="9e35319bffedab8b36ad44d8f377cb4f1733bcec257a0b6d04d94f01486ddb38"
$installer=Join-Path $env:TEMP "python-$version-amd64.exe"
$installerUrl="https://www.python.org/ftp/python/$version/python-$version-amd64.exe"
$buildPy=Join-Path $env:TEMP "O2N-Python-$version"
if(-not(Test-Path $zip)){Invoke-WebRequest $url -OutFile $zip}
$actual=(Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
if($actual -ne $sha){throw "Python embeddable archive SHA-256 mismatch: $actual"}
if(Test-Path $pyRoot){Remove-Item -Recurse -Force $pyRoot}
New-Item -ItemType Directory -Force $pyRoot | Out-Null
Expand-Archive $zip -DestinationPath $pyRoot
if(-not(Test-Path (Join-Path $pyRoot "python.exe"))){throw "Python embeddable package did not contain python.exe"}
if(-not(Test-Path $installer)){Invoke-WebRequest $installerUrl -OutFile $installer}
$sig=Get-AuthenticodeSignature $installer
if($sig.Status -ne "Valid" -or $sig.SignerCertificate.Subject -notmatch "Python Software Foundation"){throw "Python installer signature validation failed"}
if(Test-Path $buildPy){Remove-Item -Recurse -Force $buildPy}
$installArgs=@("/quiet","InstallAllUsers=0","TargetDir=$buildPy","Include_pip=1","Include_launcher=0","Include_test=0","PrependPath=0","Shortcuts=0")
$p=Start-Process -FilePath $installer -ArgumentList $installArgs -Wait -PassThru
if($p.ExitCode -notin @(0,3010)){throw "Temporary Python build installation failed: $($p.ExitCode)"}
$buildPython=Join-Path $buildPy "python.exe"
$site=Join-Path $pyRoot "Lib\site-packages"
New-Item -ItemType Directory -Force $site | Out-Null
& $buildPython -m pip install --disable-pip-version-check --no-warn-script-location --only-binary=:all: --target $site "lz4==4.4.5" "backports.zstd==1.8.1"
if($LASTEXITCODE -ne 0){throw "Installing pinned extractor dependencies into bundled Python failed"}
$pth=Join-Path $pyRoot "python313._pth"
$pthText=@("python313.zip",".","Lib\site-packages","import site") -join [Environment]::NewLine
[IO.File]::WriteAllText($pth,$pthText,(New-Object System.Text.UTF8Encoding($false)))
& (Join-Path $pyRoot "python.exe") -c "import sys,lz4,backports.zstd; print(sys.version); print('bundled extractor dependencies OK')"
if($LASTEXITCODE -ne 0){throw "Bundled Python runtime smoke test failed"}
Copy-Item (Join-Path $buildPy "LICENSE.txt") (Join-Path $pyRoot "LICENSE.txt") -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $buildPy
Write-Host "Prepared relocatable CPython $version runtime at $pyRoot"
