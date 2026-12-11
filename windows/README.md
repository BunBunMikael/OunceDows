# Windows build instructions

These scripts run on a Windows x64 build host. They do not install MSYS2 on the
target PC. The release carries required non-system runtime DLLs beside the
programs and carries a relocatable Python runtime in its first-run payload.

## Build host

Required build-host components:

- Windows 10/11 x64.
- MSYS2 UCRT64 GCC toolchain, CMake, Ninja and Python (installed by the setup script).
- devkitPro Switch toolchain packages (installed by the setup script).
- .NET 10 SDK.
- Git and Python 3.
- MSYS2 UCRT64, installed only on the build host.

Run once from PowerShell:

    .\windows\setup-build-host.ps1 -InstallMSYS2

Set MSYS2_ROOT and install the official Switch packages:

    $env:MSYS2_ROOT = "C:\msys64"
    .\windows\setup-devkitpro.ps1 -MSYS2Root $env:MSYS2_ROOT

The setup script verifies the devkitPro signing key, configures the official
package repositories, installs the Switch toolchain, and sets DEVKITPRO and
DEVKITA64 in the current PowerShell session.

## Build sequence

Run the commands from this repository:

    .\windows\build-windows-toolkit.ps1

Then, from PowerShell:

    .\windows\build-desktop.ps1

The toolkit build checks out the pinned original upstream commit, applies
small deterministic Windows-only source adaptations in the working checkout,
builds the Switch-targeted runtime and settings NRO, builds the native shader
compiler and self-contained .NET translator, prepares the relocatable Python
runtime, collects license texts, audits PE imports and emits the toolkit ZIP.

The desktop build creates the Windows GUI, builds FFmpeg from its signed LGPL source with pinned libvpx, stages the initial setup payload (upstream source archive, toolkit ZIP, Python runtime, FFmpeg binaries and corresponding FFmpeg/libvpx source archive), and audits GUI and Python-extension PE imports.

## Output

- \`dist/ounce2nx-toolkit-windows-x86_64.zip\`
- \`dist/hacbrewpack-source-<commit>.zip\`
- \`dist/Ounce2NX-Windows-x64.zip\`

The desktop ZIP launches from `Ounce2NX-Windows-x64/bin/ounce2nx-gui.exe`; the adjacent `share/` folder contains the first-run payload.

## Important

The current implementation is a build pipeline under active development.
Do not distribute a build until it has completed on Windows and passed a clean
Windows 10 test. The PE audit fails closed on unresolved non-system DLLs.
A successful script parse or a successful individual component build does not
prove the full workflow works.


## Dependency completeness

The Windows bootstrap installs the same Switch toolchain family used by the upstream release workflow, plus the explicit portlibs required by Borealis' Switch renderer. This includes `switch-glm` (the GLM headers used by Borealis' deko3d NanoVG renderer) and `uam` (the stock shader compiler used by the upstream shader build). The bootstrap verifies the expected executables and GLM header before compiling.

Borealis is pinned by upstream's `scripts/fetch-borealis.sh`. The Windows build then runs `git submodule update --init --recursive` for that exact checkout, rather than initializing only SDL. This fetches every submodule recorded by Borealis (including SDL and GLFW) and fails if any submodule remains uninitialized or points at the wrong commit.
