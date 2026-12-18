#!/usr/bin/env python3
"""Assemble the Windows x64 toolkit ZIP; fail closed on missing components."""
from __future__ import annotations
import argparse, hashlib, importlib.util, json, os, shutil, subprocess, sys, time, zipfile
from pathlib import Path

def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(1<<20),b""): h.update(b)
 return h.hexdigest()

def main():
 ap=argparse.ArgumentParser()
 ap.add_argument("--source",required=True,type=Path)
 ap.add_argument("--out",required=True,type=Path)
 ap.add_argument("--objdump",default="objdump")
 ap.add_argument("--dll-search",action="append",default=[],type=Path)
 ap.add_argument("--msys2-root",type=Path)
 a=ap.parse_args(); root=a.source.resolve(); out=a.out.resolve()
 dkp=Path(os.environ.get("DEVKITPRO",""))
 required=[
  ("build/o2n-game.nso",root/"build/o2n-game.nso"),
  ("build/Ounce2NX.nro",root/"build/Ounce2NX.nro"),
  ("external/bin/hacbrewpack.exe",root/"external/bin/hacbrewpack.exe"),
  ("external/bin/npdmtool.exe",dkp/"tools/bin/npdmtool.exe"),
  ("external/bin/nacptool.exe",dkp/"tools/bin/nacptool.exe"),
  ("external/bin/o2n-uam.exe",root/"external/bin/o2n-uam.exe")]
 for rel,p in required:
  if not p.is_file(): raise SystemExit(f"required artifact missing: {rel} ({p})")
 xlate=root/"external/xlate"
 for n in ("o2n_xlate.exe","o2n_xlate.dll","coreclr.dll"):
  if not (xlate/n).is_file(): raise SystemExit(f"self-contained translator file missing: external/xlate/{n}")
 out.mkdir(parents=True,exist_ok=True)
 stage=out/"stage-toolkit"
 if stage.exists(): shutil.rmtree(stage)
 stage.mkdir(parents=True)
 def cp(src,rel):
  dst=stage/rel; dst.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(src,dst)
 # Reuse the upstream NSO parser directly. Since v0.1.5 (unchanged in v0.1.6)
 # it lives in scripts/o2n_nso.py; build-toolkit.py imports it as a module and
 # no longer exports nso_segments or STOCK_UAM_TEXT itself.
 nso_module=root/"scripts/o2n_nso.py"
 spec=importlib.util.spec_from_file_location("o2n_nso",nso_module)
 if spec is None or spec.loader is None: raise SystemExit("could not load upstream NSO inspection module")
 upstream=importlib.util.module_from_spec(spec); spec.loader.exec_module(upstream)
 try: stock_uam=upstream.built_with_stock_uam(root/"build/o2n-game.nso")
 except Exception as e: raise SystemExit(f"could not inspect Switch runtime NSO: {e}")
 if stock_uam:
  raise SystemExit("Switch runtime was built with stock uam; rebuild after the Windows uam patch before packaging")
 for rel,p in required: cp(p,rel)
 for p in xlate.rglob("*"):
  if p.is_file() and p.suffix.lower()!=".pdb": cp(p,"external/xlate/"+p.relative_to(xlate).as_posix())
 lic=root/"build/toolkit-licenses"
 if not lic.is_dir(): raise SystemExit("build/toolkit-licenses missing; run upstream license collector")
 for p in lic.rglob("*"):
  if p.is_file(): cp(p,"build/licenses/"+p.relative_to(lic).as_posix())
 if a.msys2_root:
  mlic=a.msys2_root/"ucrt64/share/licenses"
  if mlic.is_dir():
   for p in mlic.rglob("*"):
    if p.is_file(): cp(p,"build/licenses/msys2/"+p.relative_to(mlic).as_posix())
 cmd=[sys.executable,str(Path(__file__).with_name("audit-pe-dependencies.py")),"--root",str(stage),"--objdump",a.objdump,"--manifest",str(out/"pe-dependencies-toolkit.json")]
 for p in a.dll_search: cmd += ["--search",str(p)]
 if subprocess.run(cmd).returncode: raise SystemExit("PE dependency audit failed; refusing ZIP")
 files={p.relative_to(stage).as_posix():sha(p) for p in sorted(stage.rglob("*")) if p.is_file() and p.name!="manifest.json"}
 try: commit=subprocess.check_output(["git","-C",str(root),"rev-parse","HEAD"],text=True).strip()
 except Exception: commit="unknown"
 manifest={"commit":commit,"os":"windows","arch":"x86_64","built":time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime()),"files":files,"runtime_policy":"bundle non-system PE DLLs; exclude Windows system DLLs"}
 (stage/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n",encoding="utf-8")
 out.mkdir(parents=True,exist_ok=True); target=out/"ounce2nx-toolkit-windows-x86_64.zip"; tmp=target.with_suffix(".zip.tmp")
 with zipfile.ZipFile(tmp,"w",zipfile.ZIP_DEFLATED) as z:
  for p in sorted(stage.rglob("*")):
   if p.is_file(): z.write(p,p.relative_to(stage).as_posix())
 tmp.replace(target)
 # GPL-2.0 requires the corresponding hacBrewPack source to accompany the binary.
 hbp_src=root/"external/hacBrewPack-src"
 hbp_commit=subprocess.check_output(["git","-C",str(hbp_src),"rev-parse","HEAD"],text=True).strip()
 expected="1a5f378c1b5747c603f4a50a4a97d86cc7c05fd4"
 if hbp_commit!=expected: raise SystemExit("hacBrewPack source checkout does not match the pinned binary source")
 mbed=root/"external/mbedtls-2.16.12.tar.gz"
 if not mbed.is_file(): raise SystemExit("pinned Mbed TLS source archive missing")
 source_zip=out/f"hacbrewpack-source-{hbp_commit[:12]}.zip"
 tmp_source=source_zip.with_suffix(".zip.tmp")
 prefix=f"hacBrewPack-{hbp_commit[:12]}/"
 subprocess.run(["git","-C",str(hbp_src),"archive","--format=zip","--prefix="+prefix,"-o",str(tmp_source),hbp_commit,"--",".",":(exclude)src/mbedtls"],check=True)
 with zipfile.ZipFile(tmp_source,"a",zipfile.ZIP_DEFLATED) as z:
  z.write(mbed,"mbedtls-2.16.12.tar.gz")
  build_script=root/"scripts/build-hacbrewpack.sh"
  if build_script.is_file(): z.write(build_script,"build-hacbrewpack.sh")
  windows_script=Path(__file__).with_name("build-hacbrewpack.ps1")
  z.write(windows_script,"build-hacbrewpack-windows.ps1")
  z.writestr("README.txt","Corresponding GPL-2.0 hacBrewPack source. Built from the pinned commit against the official Mbed TLS 2.16.12 archive included here. Windows build adapter included.\n")
 tmp_source.replace(source_zip)
 sums=f"{sha(target)}  {target.name}\n{sha(source_zip)}  {source_zip.name}\n"
 (out/"SHA256SUMS").write_text(sums,encoding="ascii")
 print(f"Created {target} and {source_zip}")
if __name__=="__main__": main()
