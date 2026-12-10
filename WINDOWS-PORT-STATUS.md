# Windows port status

Last updated: 2026-12-10

## Repository baseline

- Target repository: `BunBunMikael/OunceDows`
- Default branch: `main`
- Baseline was a single 11-byte README; there was no existing implementation to preserve.
- Original source reference: `traumzip/Ounce2NX` (read-only).

## Completed in this work session

- Replaced the placeholder README with the project scope and explicit incomplete-status notice.
- Added `PORTING.md` with the full component inventory, build-host strategy, known upstream constraints, and release acceptance criteria.
- Confirmed upstream `o2n_fetch.system_tag()` already maps Windows to the `windows` toolkit platform and maps AMD64/x64 to `x86_64`.
- Confirmed upstream GUI CMake configuration explicitly supports Windows and has Windows-specific executable handling.
- Confirmed upstream engine selects a bundled `python/python.exe` on Windows.
- Confirmed upstream toolkit packer adds `.exe` suffixes on Windows, but its dependency validation remains Linux-specific (uses `objdump` / `ldd`).
- Confirmed the shader build script's self-contained .NET publishing logic and hacBrewPack build script still need Windows-specific adaptations.

## Not yet completed

No native Windows binaries have been built in this session. No end-to-end Windows test has been run. No toolkit ZIP is ready for distribution.

The next implementation stages are:

1. Add Windows-native build scripts for uam and hacBrewPack, including pinned source verification.
2. Make the shader translator publish as self-contained `win-x64`.
3. Replace the extractor's absolute-path virtualenv assumption with a relocatable bundled Python layout.
4. Add a Windows-aware toolkit packer that audits PE imports and collects only required redistributable DLLs.
5. Build and package the GUI, Switch runtime and settings NRO using Windows-hosted toolchains.
6. Bundle and verify FFmpeg and all runtime dependencies.
7. Run a clean-machine Windows 10 x64 end-to-end test before release.

## Important distinction

The GUI is not the whole application. A Windows GUI executable without the engine, shader pipeline, Switch-targeted outputs, NSP packer, and their dependencies is not a functional OunceDows release.


## Additional implementation committed

- `windows/setup-build-host.ps1`: installs/configures MSYS2 UCRT64 build-host packages.
- `windows/build-hacbrewpack.ps1`: checks out the pinned hacBrewPack source and Mbed TLS archive, verifies the archive SHA-256, and builds a Windows executable.
- `windows/build-shader-tools.ps1`: builds the pinned patched uam compiler and publishes the translator self-contained for win-x64.
- `windows/audit-pe-dependencies.py`: recursively audits PE imports, collects non-system DLLs, and fails on unresolved imports.
- `windows/package-toolkit.py`: assembles the toolkit ZIP and requires all runtime/tool payloads before packaging.
- `windows/build-windows-toolkit.ps1`: orchestrates the Switch toolchain, shader tools, runtime, settings NRO, licensing and packaging.
- `windows/build-desktop.ps1`: builds and stages the native desktop GUI and audits its PE dependencies.
- `.github/workflows/windows-build.yml`: performs static Python and PowerShell syntax validation on Windows runners.

## Remaining blockers / work

- The relocatable CPython distribution must be provisioned under `external/python`; the toolkit packer intentionally refuses to package without it.
- The Windows hacBrewPack and uam builds need execution on a real Windows/MSYS2 UCRT64 host. Their compiler/linker behavior has not been verified here.
- The GUI build needs a Windows x64 Visual Studio environment and a complete build/test pass.
- The Switch build depends on the Windows devkitPro installation including libnx, deko3d and the required portlibs.
- The end-to-end toolkit package and GUI package have not yet been generated or smoke-tested.
- The workflow currently validates scripts only; it does not claim to build the full application in GitHub Actions.

These files are implementation code and build orchestration, not evidence of a successful Windows binary build.


## Further implementation committed

- Added Windows UCRT64 build-host setup and native GUI packaging instructions.
- Added a relocatable CPython 3.13.17 embeddable runtime stage, with SHA-256 verification of the embeddable archive, signature validation of the temporary installer, and pinned `lz4` / `backports.zstd` dependencies.
- Added FFmpeg staging from a Windows essentials build, verifying the publisher-provided SHA-256 sidecar and checking for the required `libvpx-vp9` encoder.
- Added Windows-only upstream adaptations for the `.exe` uam path, win-x64 .NET RID, Windows venv path, and child-process PATH for bundled FFmpeg.
- Added a first-run payload to the GUI distribution using the upstream `payload.json` contract: pinned source archive, toolkit archive, Python runtime, and hacBrewPack source archive.
- Added corresponding source-archive generation for the GPL-2.0 hacBrewPack binary.

## Current validation boundary

Only repository writes and source inspection have been completed in this environment. The Windows workflow has not yet run. No Windows binaries, release ZIPs, or clean-machine tests are claimed. The build adapters may still need corrections discovered by an actual Windows build; the next gate is running the Windows CI parser checks, then executing the build scripts on a configured Windows x64 host.


## CI state at latest check

- Windows static-validation workflow run: `48601323272` (run 35), queued at the time checked.
- This workflow validates Python syntax and PowerShell parsing only. It is not a native component build.

## Distribution compliance item still open

The staged FFmpeg package is a static GPLv3 build. Before redistributing it, the matching complete corresponding source and build configuration for that exact binary must be included or otherwise made available in a GPL-compliant manner. The current staging script copies the archive's license/readme files but does not yet establish a complete corresponding-source package. This is a release blocker, not something to waive.
