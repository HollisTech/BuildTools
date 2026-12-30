
# Build Tools

## Powershell scripts and modules for building Visual Studio based msbuild C/C++ projects, focused on Windows driver projects.

### Basic Usage
1. Add this repo as a submodule to a visual studio driver project. 
1. From powershell optionally add HTS extensions to the project .vxcproj file using [updateProject](docs/updateProject.md).
1. Use [build](docs/build.md) to build the project.

# Scripts

## [build](docs/build.md)
Build a Visual Studio solution or project using the specified environment.

The build can optionally run [CodeQL](docs/codeql.md) static analysis of the
driver source code (`-codeql`), and create a driver verification log from the
results (`-dvl`).

`-buildSystem cargo` builds a Rust driver package through `cargo wdk` with the
same parameters, the same three log files, the same warning policy and the same
`bin/<config>/<platform>/` layout. The
[cargo contract](docs/internal/cargo-contract.md) is the nine-element contract
that defines what "supports Rust builds" means; `-codeql`/`-dvl`/`-properties`/
`-platforms x86|Win32` are refused by name rather than silently ignored, and
[tests/test-rust.ps1](tests/test-rust.ps1) asserts the contract element by
element. `-toolset` names the toolchain that supplies what cargo does not -
libclang for bindgen, the SDK signing tools, and the WDK content root - which
[cargoEnv](docs/cargoEnv.md) resolves and reports the rule for; `cargo-wdk`
itself is installed at the pinned version when it is missing.

## [cargoEnv](docs/cargoEnv.md)
Resolves the toolchain environment the cargo build path needs - libclang for
bindgen, the SDK signing tools cargo-wdk signs the package with, and the WDK
content root wdk-build reads headers from - from a toolset hint, instead of
expecting any of them at a fixed path. A WDK restored from nuget is validated
rather than assumed: a package whose paths do not resolve is an error naming the
package, not a silent fall back to the machine's installed WDK.


## [codeql](docs/codeql.md)
Install, and report on, the three CodeQL components used for Windows driver
analysis: the CLI, the query packs the driver suites need, and dvl.exe.

[codeql.json](codeql.json) describes those three, so a project pins its
toolchain in one place and otherwise inherits the versions these tools were
tested with.

## [createCab](docs/createCab.md)
Creates a CAB file from a list of files.

## [driverProject](docs/driverProject.md)
Create a driver project from an existing 
sample in a local copy of the github 
repo https://github.com/microsoft/Windows-driver-samples.

## [signobject](docs/signobject.md)
Signs a list of files using signtool.exe and a certificate specified in a json config file.

## [updateProject](docs/updateProject.md)
Add HTS extensions to msbuild project file

## [updatesyms](docs/updatesyms.md)
Update symbol store with binary files

## [versionfiles](docs/versionfiles.md)
Generate version files for the project.

## [wdkEnv](docs/wdkEnv.md)
Sets up the development environment for the Windows Driver Kit (WDK).
