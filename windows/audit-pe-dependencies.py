#!/usr/bin/env python3
"""Audit PE imports and collect non-system runtime DLLs for a portable bundle.

Requires objdump.exe from the MSYS2 UCRT64 build environment. This tool never
copies Windows API-set, KnownDLL, or System32 dependencies. It resolves DLLs
only from explicit search roots, recursively audits copied DLLs, and fails on
unresolved non-system imports rather than producing a broken ZIP.
"""
from __future__ import annotations
import argparse, hashlib, json, os, re, shutil, subprocess, sys
from pathlib import Path

SYSTEM = re.compile(r"^(?:api-ms-win-[^.]+|ext-ms-win-[^.]+|kernel32|kernelbase|user32|gdi32|"
                    r"advapi32|ole32|oleaut32|shell32|shlwapi|comdlg32|comctl32|"
                    r"ws2_32|bcrypt|crypt32|secur32|ntdll|rpcrt4|winmm|version|"
                    r"setupapi|cfgmgr32|imm32|dwmapi|uxtheme|msvcrt|ucrtbase|"
                    r"msvcp_win|gdi32full|win32u|psapi|dbghelp|"
                    r"powrprof|iphlpapi|dnsapi|userenv|profapi|normaliz|"
                    r"windowscodecs|wtsapi32|combase|iertutil|urlmon|clbcatq)"
                    r"(?:-[0-9]+)?\.dll$", re.I)

def is_windows_system(name: str) -> bool:
    # These are redistributable Visual C++ runtime components, not guaranteed
    # on a clean Windows 10 installation even if present in the build host's
    # System32 directory after Visual Studio setup.
    if re.match(r"^(?:vcruntime|msvcp|concrt|mfc|vcomp)140(?:_[a-z0-9_]+)?\.dll$", name, re.I):
        return False
    if SYSTEM.match(name):
        return True
    system_root = Path(os.environ.get("SystemRoot", r"C:\Windows"))
    return any((system_root / folder / name).is_file()
               for folder in ("System32", "SysWOW64"))


def imports(binary: Path, objdump: str) -> list[str]:
    p = subprocess.run([objdump, "-p", str(binary)], text=True, capture_output=True)
    if p.returncode:
        raise RuntimeError(f"objdump failed for {binary}: {p.stderr.strip()}")
    return sorted({m.group(1) for m in re.finditer(r"DLL Name:\s*(\S+)", p.stdout, re.I)})

def pe_candidates(root: Path) -> list[Path]:
    """Return all PE-bearing files we ship, including Python extension modules."""
    suffixes = {".exe", ".dll", ".pyd", ".ocx"}
    return sorted(p for p in root.rglob("*") if p.is_file() and p.suffix.lower() in suffixes)


def is_bundled_python_runtime(name: str, bundled_names: set[str]) -> bool:
    """Recognize CPython DLLs shipped beside the embedded python.exe.

    CPython loads pythonXY.dll from its own directory before importing .pyd
    extensions. Windows then resolves those extensions' imports against the
    already-loaded module; copying another DLL beside every extension is
    unnecessary and bloats the portable payload.
    """
    return bool(re.fullmatch(r"python\d+\.dll", name, re.I)
                and name.casefold() in bundled_names)


def sha(path: Path) -> str:
    h=hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda:f.read(1024*1024),b""): h.update(b)
    return h.hexdigest()

def main() -> int:
    ap=argparse.ArgumentParser()
    ap.add_argument("--root",required=True,type=Path)
    ap.add_argument("--search",action="append",default=[],type=Path)
    ap.add_argument("--objdump",default="objdump")
    ap.add_argument("--manifest",type=Path)
    a=ap.parse_args()
    root=a.root.resolve()
    roots=[p.resolve() for p in a.search]
    queue=pe_candidates(root)
    bundled_names={p.name.casefold() for p in queue}
    seen=set(); records=[]; missing=[]
    while queue:
        binary=queue.pop(0).resolve()
        if binary in seen: continue
        seen.add(binary)
        for name in imports(binary,a.objdump):
            if is_windows_system(name): continue
            if is_bundled_python_runtime(name, bundled_names): continue
            local=binary.parent/name
            found=local if local.is_file() else next((p/name for p in roots if (p/name).is_file()),None)
            if found is None:
                missing.append({"binary":str(binary.relative_to(root)) if binary.is_relative_to(root) else str(binary),"dll":name})
                continue
            dest=binary.parent/name
            if not dest.exists() and found.resolve()!=dest.resolve():
                shutil.copy2(found,dest)
                queue.append(dest)
                records.append({"file":str(dest.relative_to(root)) if dest.is_relative_to(root) else str(dest),"source":str(found),"sha256":sha(dest)})
            elif dest.is_file() and dest not in seen:
                queue.append(dest)
    result={"format":1,"binaries":[str(p.relative_to(root)) for p in sorted(seen) if p.is_relative_to(root)],
            "bundled_dlls":records,"unresolved":missing}
    if a.manifest:
        a.manifest.write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    print(json.dumps(result,indent=2))
    return 1 if missing else 0
if __name__=="__main__": raise SystemExit(main())
