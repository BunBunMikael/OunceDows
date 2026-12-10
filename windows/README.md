# Windows build instructions

These scripts run on a Windows x64 build host. They do not install MSYS2 on the
target PC. The release carries required non-system runtime DLLs beside the
programs and carries a relocatable Python runtime in its first-run payload.

## Build host

Required build-host components:

- Windows 10/11 x64.
- Visual Studio 2022 x64 Native Tools PowerShell with the C++ workload.
- Windows devkitPro installation with devkitA64, libnx, deko3d and switch-tools.
- .NET 10 SDK.
- Git and Python 3.
- MSYS2 UCRT64, installed only on the build host.

Run once from PowerShell:

    .\windows\setup-build-host.ps1 -InstallMSYS2

Set the environment variables for the current PowerShell session:

    $env:MSYS2_ROOT = "C:\msys64"
    $env:DEVKITPRO = "C:\devkitPro"

Install devkitPro separately; its Switch packages are not interchangeable with
the MSYS2 UCRT64 packages.

## Build sequence

Run the commands from this repository:

    .\windows\build-windows-toolkit.ps1

Then, from Visual Studio 2022 x64 Native Tools PowerShell:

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
