# OunceDows

Native Windows x64 port and portable distribution work for the original
[traumzip/Ounce2NX](https://github.com/traumzip/Ounce2NX).

## Project requirements

- Windows 10 x64 (including Enterprise LTSC 21H2).
- Native Windows GUI, engine, and toolkit executables.
- No WSL, Linux subsystem, VM, or Linux-hosted application.
- Portable distribution: no MSYS2 installation or development toolchain
  required on the target PC.
- MSYS2 UCRT64 runtime DLLs may be redistributed beside the executables,
  subject to each component's license.
- The original upstream repository is read-only. All port work belongs here.

## Updating upstream Ounce2NX

The **Check upstream Ounce2NX updates** workflow checks the original upstream
default branch every Tuesday and can also be started manually from the Actions
tab. When it finds a newer commit, it updates both pinned checkout references
in the Windows build workflow and opens or refreshes a pull request.

The updater dispatches the Windows build workflow against the proposed pull
request branch, including the full native build and artifact upload. Review
the build run and merge the pull request to adopt that upstream revision. The merge then triggers the normal build on
main; the resulting distribution is available in that run's artifacts.
The updater never writes to the upstream repository and does not automatically
merge upstream changes.

## Current state

This repository is the port workspace. The Windows port is not yet complete,
and no full Windows build or end-to-end test is claimed.

See [PORTING.md](PORTING.md) for the component inventory, build strategy,
known compatibility work, and release acceptance criteria.

## Source and licensing

The application source is derived from the original Ounce2NX project.
Third-party components retain their own licenses and notices. The build must
record pinned source revisions and ship the required notices and source
offers/archives where their licenses require them.

Only use game dumps and keys that you are legally entitled to use.
