[CmdletBinding()]
param([string]$SourceRoot=(Join-Path $PSScriptRoot "..\work\Ounce2NX"))
$ErrorActionPreference="Stop"
Set-StrictMode -Version Latest
$root=(Resolve-Path $SourceRoot).Path

# SDL's main-to-SDL_main macro is needed by the desktop entry point, but this
# translation unit also has a Columns::main view member. Keep SDL's event API
# while disabling only the entry-point rename in desk.cpp.
$desk=Join-Path $root "src\\gui\\desk.cpp"
$d=Get-Content $desk -Raw
$oldSdlInclude='#include <SDL2/SDL.h>'
$newSdlInclude=@'
#include <SDL2/SDL.h>
#ifdef main
#undef main
#endif
'@
if($d.Contains($oldSdlInclude) -and -not $d.Contains("#undef main")){
    $d=$d.Replace($oldSdlInclude,$newSdlInclude.TrimEnd())
    [IO.File]::WriteAllText($desk,$d,(New-Object System.Text.UTF8Encoding($false)))
}
elseif(-not $d.Contains("#undef main")){
    throw "Could not locate SDL include in src/gui/desk.cpp for main macro compatibility patch"
}
# SDL2's Windows startup library calls an unmangled SDL_main symbol.
# Define that entry point explicitly; other platforms retain the ordinary main.
$guiMain=Join-Path $root "src\\gui\\main.cpp"
$gm=Get-Content $guiMain -Raw
$oldMain='int main(int argc, char* argv[])'
$newMain=@'
#if defined(_WIN32)
extern "C" int SDL_main(int argc, char* argv[])
#else
int main(int argc, char* argv[])
#endif
'@
if($gm.Contains($oldMain)){
    $gm=$gm.Replace($oldMain,$newMain.TrimEnd())
    [IO.File]::WriteAllText($guiMain,$gm,(New-Object System.Text.UTF8Encoding($false)))
}
elseif(-not $gm.Contains('extern "C" int SDL_main(int argc, char* argv[])')){
    throw "Could not patch desktop entry point for SDL2 Windows startup"
}
$make=Join-Path $root "app\Makefile"
$m=Get-Content $make -Raw
$old='ifneq ($(wildcard $(abspath $(TOPDIR)/../external/bin/o2n-uam)),)'
$new='ifneq ($(wildcard $(abspath $(TOPDIR)/../external/bin/o2n-uam) $(abspath $(TOPDIR)/../external/bin/o2n-uam.exe)),)'
if($m.Contains($old)){$m=$m.Replace($old,$new);[IO.File]::WriteAllText($make,$m,(New-Object System.Text.UTF8Encoding($false)))}
elseif(-not $m.Contains($new)){throw "Could not locate uam feature-detection line in app/Makefile"}
$engine=Join-Path $root "src\gui\engine.cpp"
$e=Get-Content $engine -Raw
$oldEnv='    EnvList envs;'
$newEnv=@'
    EnvList envs;
#ifdef _WIN32
    if (!payloadDir().empty()) {
        const char* oldPath = std::getenv("PATH");
        envs.emplace_back("PATH", payloadDir() + "/ffmpeg/bin;" + (oldPath ? oldPath : ""));
    }
#endif
'@
if($e.Contains($oldEnv)){$e=$e.Replace($oldEnv,$newEnv.TrimEnd());[IO.File]::WriteAllText($engine,$e,(New-Object System.Text.UTF8Encoding($false)))}
elseif(-not $e.Contains('payloadDir() + "/ffmpeg/bin;"')){throw "Could not patch GUI child-process PATH for bundled FFmpeg"}
$shader=Join-Path $root "scripts\build-shader-tools.sh"
$s=Get-Content $shader -Raw
$old='UAM_BIN="$ROOT/external/bin/o2n-uam"'
$new=@'
UAM_BIN="$ROOT/external/bin/o2n-uam"
UAM_OUTPUT="$UAM_SRC/build/uam"
if [ "$OS" = "Windows_NT" ] || [[ "$OSTYPE" == msys* ]]; then
    UAM_BIN="$UAM_BIN.exe"
    UAM_OUTPUT="$UAM_SRC/build/uam.exe"
fi
'@
$s=$s.Replace($old,$new.TrimEnd())
$s=$s.Replace('cp "$UAM_SRC/build/uam" "$UAM_BIN.tmp"','cp "$UAM_OUTPUT" "$UAM_BIN.tmp"')
$venv=@'
VENV_PY="$VENV/bin/python3"
if [ "$OS" = "Windows_NT" ] || [[ "$OSTYPE" == msys* ]]; then VENV_PY="$VENV/Scripts/python.exe"; fi
'@
$s=$s.Replace('if [ "$FORCE" = 1 ] || [ ! -x "$VENV/bin/python3" ]; then',$venv.TrimEnd() + [Environment]::NewLine + 'if [ "$FORCE" = 1 ] || [ ! -x "$VENV_PY" ]; then')
$s=$s.Replace('"$VENV/bin/python3" -m pip install','"$VENV_PY" -m pip install')
$s=$s.Replace('case "$(uname -m)" in','if [ "$OS" = "Windows_NT" ] || [[ "$OSTYPE" == msys* ]]; then rid=win-x64; else' + [Environment]::NewLine + '        case "$(uname -m)" in')
$s=$s.Replace('        esac' + [Environment]::NewLine + '        # No ICU','        esac' + [Environment]::NewLine + '        fi' + [Environment]::NewLine + '        # No ICU')
if(-not $s.Contains('UAM_OUTPUT=')){throw "Failed to apply Windows uam executable suffix patch"}
if(-not $s.Contains('then rid=win-x64; else')){throw "Failed to apply win-x64 .NET RID patch"}
[IO.File]::WriteAllText($shader,$s,(New-Object System.Text.UTF8Encoding($false)))

# The pinned .NET 10 runtime ships additional native runtime/support DLLs.
# Their licensing is covered by the bundled .NET LICENSE and ThirdPartyNotices.
# Keep upstream's inventory check, but recognize these legitimate runtime files.
$licenses=Join-Path $root "scripts\collect-licenses.py"
$l=Get-Content $licenses -Raw
$oldRuntimePattern='r"createdump)"'
$newRuntimePattern='r"createdump|clretwrc\.|mscorrc\.|msquic\.)"'
if($l.Contains($oldRuntimePattern)){
    $l=$l.Replace($oldRuntimePattern,$newRuntimePattern)
    [IO.File]::WriteAllText($licenses,$l,(New-Object System.Text.UTF8Encoding($false)))
}
elseif(-not $l.Contains('clretwrc\.|mscorrc\.|msquic\.')){
    throw "Could not update the pinned upstream .NET runtime license inventory"
}

# os.sync() is available on Unix but not in Windows CPython. Preserve the
# WSL durability flush where supported; native Windows builds skip this
# Unix-only call because the packer has already closed its output files.
$enginePy=Join-Path $root "tools\\engine\\o2n_engine.py"
$py=Get-Content $enginePy -Raw
$oldSync='    os.sync()  # on the disk before a push: WSL can stop right after the app closes'
$newSync=@'
    if hasattr(os, "sync"):
        os.sync()  # on the disk before a push: WSL can stop right after the app closes
'@
if($py.Contains($oldSync)){
    $py=$py.Replace($oldSync,$newSync.TrimEnd())
    [IO.File]::WriteAllText($enginePy,$py,(New-Object System.Text.UTF8Encoding($false)))
}
elseif(-not $py.Contains('if hasattr(os, "sync"):')){
    throw "Could not locate Unix-only os.sync() call in tools/engine/o2n_engine.py"
}

# The same call is also made at the end of the shader build
# (tools/shaders/o2n_shbuild.py) and could appear anywhere else upstream adds
# it, so guard every unguarded os.sync() line in the Python tools and scripts.
function Protect-OsSync([string]$path){
    $text=[IO.File]::ReadAllText($path)
    if(-not $text.Contains("os.sync()")){return $false}
    $newline=if($text.Contains("`r`n")){"`r`n"}else{"`n"}
    $out=New-Object System.Collections.Generic.List[string]
    $changed=$false
    foreach($line in [regex]::Split($text,"`r?`n")){
        $m=[regex]::Match($line,'^(\s*)os\.sync\(\)(.*)$')
        $guarded=($out.Count -gt 0) -and ($out[$out.Count-1] -match 'hasattr\(os, "sync"\):\s*$')
        if($m.Success -and -not $guarded){
            $indent=$m.Groups[1].Value
            $out.Add($indent+'if hasattr(os, "sync"):')
            $out.Add($indent+'    os.sync()'+$m.Groups[2].Value)
            $changed=$true
        }else{
            $out.Add($line)
        }
    }
    if($changed){
        [IO.File]::WriteAllText($path,($out -join $newline),(New-Object System.Text.UTF8Encoding($false)))
    }
    return $changed
}
foreach($sub in @("tools","scripts")){
    $dir=Join-Path $root $sub
    if(Test-Path $dir){
        foreach($f in Get-ChildItem $dir -Recurse -Filter "*.py" -File){
            if(Protect-OsSync $f.FullName){Write-Host "Guarded os.sync() in $($f.FullName.Substring($root.Length+1))"}
        }
    }
}

# The Windows toolkit ships the shader compiler as external/bin/o2n-uam.exe.
# The engine's setup check accepts both names, but the shader builder (which
# stops with "uam not found") and two engine helpers build the path without
# the extension. Add it on Windows.
$uamPattern='(os\.path\.join\((?:REPO|ROOT), "external", "bin", "o2n-uam")\)'
$uamExpect=@{"tools\\engine\\o2n_engine.py"=3;"tools\\shaders\\o2n_shbuild.py"=1}
foreach($rel in $uamExpect.Keys){
    $file=Join-Path $root $rel
    $text=[IO.File]::ReadAllText($file)
    $found=[regex]::Matches($text,$uamPattern).Count
    if($found -gt 0){
        $text=[regex]::Replace($text,$uamPattern,'$1 + (".exe" if os.name == "nt" else ""))')
        [IO.File]::WriteAllText($file,$text,(New-Object System.Text.UTF8Encoding($false)))
    }
    $patched=[regex]::Matches($text,[regex]::Escape('"o2n-uam" + (".exe" if os.name == "nt" else "")')).Count
    if($patched -lt $uamExpect[$rel]){
        throw "Could not make the o2n-uam path Windows-aware in $rel (patched $patched, expected $($uamExpect[$rel]))"
    }
}

# o2n_shpack.py encodes each input pair as <dksh dir>:<metadata dir>.
# On Windows, split at the colon immediately before the second drive prefix.
# rsplit() is incorrect because it splits at the metadata path drive colon.
$shpack=Join-Path $root "tools\\host\\o2n_shpack.py"
$sp=Get-Content $shpack -Raw
$oldPair='dk, meta = p.split(":", 1)'
$oldRsplit='dk, meta = p.rsplit(":", 1)'
$newPair=@'
        pair = re.match(r"^(.*):([A-Za-z]:[\\/].*)$", p)
        if pair:
            dk, meta = pair.groups()
        else:
            dk, meta = p.split(":", 1)
'@
if($sp.Contains($oldPair)){
    $sp=$sp.Replace($oldPair,$newPair.TrimEnd())
}
elseif($sp.Contains($oldRsplit)){
    $sp=$sp.Replace($oldRsplit,$newPair.TrimEnd())
}
elseif(-not $sp.Contains('pair = re.match(r"^(.*):([A-Za-z]:[\\/].*)$", p)')){
    throw "Could not make o2n_shpack.py parse Windows drive-letter paths"
}
if(-not $sp.Contains("import re")){
    $sp=$sp.Replace("import os" + [Environment]::NewLine, "import os" + [Environment]::NewLine + "import re" + [Environment]::NewLine)
}
[IO.File]::WriteAllText($shpack,$sp,(New-Object System.Text.UTF8Encoding($false)))

Write-Host "Applied Windows compatibility and .NET runtime license-inventory patches to pinned upstream."
