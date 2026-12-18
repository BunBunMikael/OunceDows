# OunceDows Windows port status

Last updated: 2026-12-18

## Upstream version

The build is pinned to Ounce2NX v0.1.6 (`d42c9c46c54e927bdc6679576cc318cc84638acb`, "Version 0.1.6: experimental Mewgenics, Pokopia 3.0.0, DLC support"). Moving the pin from v0.1.5 required these Windows-side changes:

- Pin updated in `windows/build-windows-toolkit.ps1` and both checkouts in `.github/workflows/windows-build.yml`.
- `windows/build-shader-tools.ps1` now publishes the shader translator with the path-mapping and no-source-link flags that upstream 0.1.6 added to `scripts/build-shader-tools.sh`.
- Checked against the 0.1.6 source: every anchor used by `windows/apply-upstream-patches.ps1` still exists, the 0.1.6 uam patch applies cleanly to the pinned uam commit, `scripts/o2n_nso.py` (used by `package-toolkit.py`) is unchanged, and the pinned Borealis, hacBrewPack, Mbed TLS and Python package versions are unchanged. A native Windows build of 0.1.6 has not been run.

## Scope and source policy

- Target: native Windows x64, including Windows 10 Enterprise LTSC 21H2.
- Application: complete original `traumzip/Ounce2NX` workflow.
- The upstream repository is read-only. All Windows adaptations and packaging live in this repository.
- No WSL, Linux VM, or Linux-wrapped target application.
- MSYS2 UCRT64 is a build-host toolchain only. Required non-system DLLs are collected into the distribution; the target PC must not need MSYS2 installed.

## Implemented build and packaging work

- Windows PowerShell build-host setup for MSYS2 UCRT64.
- Deterministic Windows adaptations for the upstream uam executable suffix, Windows venv path, win-x64 .NET publishing, and child-process FFmpeg PATH.
- Pinned hacBrewPack and Mbed TLS source/build adapter, plus a corresponding-source archive.
- Pinned uam build and self-contained win-x64 .NET shader translator publishing.
- Relocatable CPython 3.13.17 runtime staging with pinned `lz4` and `backports.zstd`.
- PE dependency collection, including Python `.pyd` extension modules; Visual C++ redistributable DLLs are treated as redistributable, not Windows system files.
- Toolkit ZIP assembly with per-file SHA-256 manifest and fail-closed missing-dependency checks.
- Native desktop GUI packaging and first-run payload generation.
- FFmpeg is now built from the signed FFmpeg 8.0.4 source with pinned libvpx v1.15.2. The build disables autodetection and does not enable GPL or nonfree FFmpeg components. The app payload includes the corresponding FFmpeg/libvpx source archive, source signature, public key, and build script.
- CI applies the Windows adaptations to the exact pinned upstream commit, runs Python regression tests, checks the FFmpeg Bash script syntax, and parses all PowerShell scripts.

## Validation completed

- GitHub Actions run `48607154659` completed successfully for commit `dd6cd7d87bbcfcb20554021b88b41324326db813`.
- That run validated Python syntax, PE-audit regression tests, PowerShell parsing, and the upstream patch application against the pinned original source.
- Later changes add the LGPL FFmpeg source-build path, its source archive, and additional build prerequisites. Their workflow run must complete before those changes are considered statically validated.

## Still unverified / release blockers

1. The complete Windows toolkit build has not yet been executed on a configured Windows/MSYS2/devkitPro host.
2. The hacBrewPack, uam, .NET translator, Switch runtime, settings NRO, and GUI have not yet been confirmed as successfully built together.
3. The FFmpeg 8.0.4 + libvpx 1.15.2 source build has not yet been executed; its compiler/configure assumptions still need a real build.
4. The PE audit has not yet been run against the final complete application and toolkit binaries.
5. The final ZIPs have not yet been launched and exercised on a clean Windows 10 LTSC 21H2 machine.
6. End-to-end acceptance tests remain: first-run install, engine doctor, game/profile discovery, NUP inspection, NSP build, shader extraction/translation/compilation, movie processing, transfer paths supported on Windows, and settings-app packaging.

## Handoff rule

Do not call the port ready for user testing until the native build produces both distribution ZIPs, all PE imports resolve without MSYS2 on the target, and the clean-machine smoke test passes. Source code committed and static CI passing are not substitutes for a successful native build.
