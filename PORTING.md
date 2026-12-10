# Windows port implementation plan

## Scope

Port the complete original `traumzip/Ounce2NX` workflow to Windows x64.
The desktop GUI, Python engine, host-side command-line tools, shader pipeline,
Switch runtime, settings application, and NSP packaging path are all in scope.
The Switch binaries remain AArch64/Switch-targeted outputs, cross-compiled by
the Windows-hosted devkitPro toolchain; they are not Windows executables.

The upstream repository is a read-only source. Do not push changes there and
do not substitute another fork.

## Component inventory

| Component | Upstream location | Windows work required |
|---|---|---|
| Desktop GUI | `src/gui` | Build with MSVC/CMake/Ninja; verify SDL2 and Borealis integration; package resources and runtime DLLs |
| Engine and CLI | `tools/engine`, `scripts`, `tools/host` | Bundle a relocatable CPython runtime; audit subprocess paths, quoting, filesystem paths and Windows-specific operations |
| Switch game runtime | `app`, `src/game`, `src/runtime` | Build with Windows devkitPro/devkitA64 and required Switch libraries |
| Settings NRO | `src/settings` | Cross-build with Windows CMake/Ninja and Switch toolchain |
| Shader compiler | `tools/shaders/uam` | Build pinned, patched uam as a native Windows executable; bundle non-system UCRT64 DLLs |
| Shader translator | `tools/shaders/xlate` | Publish self-contained `win-x64`; include .NET runtime notices |
| Shader extractor | `tools/shaders` | Bundle Python and pinned `lz4` / `backports.zstd` packages without an absolute-path venv |
| NSP packer | `scripts/build-hacbrewpack.sh` | Build pinned hacBrewPack for Windows against the pinned Mbed TLS release; preserve GPL source and notices |
| Switch utilities | devkitPro toolchain | Package required `npdmtool`, `nacptool`, and other required executables with license metadata |
| Movie conversion | engine FFmpeg integration | Bundle Windows FFmpeg build and the codecs required by supported workflows, including libvpx where required |
| Distribution | `scripts/build-toolkit.py` | Add win-x64 toolkit manifest, hashes, DLL dependency audit, license collection and clean-machine smoke tests |

## Build-host strategy

The build host is Windows x64. MSVC builds the desktop GUI. MSYS2 UCRT64
provides a Windows-hosted POSIX-compatible toolchain for components whose
upstream build systems require GNU make, Meson, Bison, Flex or MinGW. The
UCRT64 runtime DLLs required by produced executables are copied into the
distribution. The target PC must not need MSYS2, MSVC, .NET SDK, CMake, Ninja,
Python, Git, or a package manager installed.

The Switch runtime and settings NRO are cross-compiled for the Switch using
the Windows-hosted devkitPro toolchain. This does not make them Windows
executables.

## Known upstream constraints

- The top-level Makefile and several build scripts are Bash/POSIX oriented.
- `scripts/build-toolkit.py` recognizes Windows executable suffixes but its
  dependency checks and release policy are currently Linux-centric.
- `scripts/build-hacbrewpack.sh` uses POSIX utilities and assumes an
  extensionless output binary.
- `scripts/build-shader-tools.sh` currently selects Linux self-contained
  .NET runtime identifiers; Windows x64 needs explicit handling.
- The engine and fetcher have Windows branches, but that alone does not prove
  every command, path, subprocess, and packaged dependency works on Windows.
- The upstream release workflow does not currently provide the complete
  native Windows toolkit.

These are implementation tasks, not reasons to drop features.

## Release acceptance criteria

A release is not complete until all of the following pass:

1. Build all components on a Windows x64 runner from pinned upstream sources.
2. Produce the desktop GUI, complete toolkit, and Switch-targeted artifacts.
3. Run the executable dependency audit and include every redistributable
   non-system DLL; do not copy Windows system DLLs.
4. Verify SHA-256 hashes and produce a machine-readable toolkit manifest.
5. Run the packaged app from a clean Windows 10 x64 environment without
   MSYS2, Python, .NET, devkitPro, or developer tools installed.
6. Exercise engine doctor, game/profile discovery, NUP inspection, NSP build,
   shader extraction/translation/compilation, movie processing, SD transfer
   paths supported on Windows, and settings-app packaging.
7. Verify licensing notices and required third-party source distributions.
8. Publish logs and test results. Never label an untested build as complete.

## Status

Initial repository requirements and component inventory documented.
Implementation and native Windows validation remain outstanding.
