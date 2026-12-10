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
