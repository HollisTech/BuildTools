# cargoEnv

Resolves the toolchain environment the cargo (Rust) build path needs. 

## Syntax
```PowerShell
cargoEnv.ps1 [[-toolset] <String>] [[-libclangPath] <String>] [[-sdkToolsPath] <String>] [[-wdkContentRoot] <String>] [[-projectPath] <String>] [[-architecture] <String>] [-githubEnv] [<CommonParameters>]
```
## Description

A cargo build starts from no Visual Studio environment at all, but three of its inputs
live in one: libclang.dll, because wdk-sys and htsvsp-abi run bindgen and bindgen
aborts without it; certmgr.exe/signtool.exe, because cargo-wdk signs the package it
produces; and the WDK content root, because wdk-build reads the headers and libraries a
driver compiles against from there.

None of the three is assumed to be at a particular path. The caller names a toolset -
the same hint [build](build.md) and [wdkEnv](wdkEnv.md) take - and this script evaluates
that toolset's own environment script. Every directory it then searches is one the
toolchain reports about itself: VCToolsInstallDir, WindowsSdkDir/WindowsSDKVersion,
and PATH as the environment script leaves it. Anything found by searching is reported
as such, with the directories that were tried, so a failure says what was looked for
and where, and a success says which rule answered.

The script changes no build behaviour: it resolves, validates and reports. It exports the
answers in the session - `LIBCLANG_PATH`, `WDKContentRoot`, and the signing tools
directory prepended to `PATH` - and, with `-githubEnv`, to `GITHUB_ENV`/`GITHUB_PATH` for
the steps that follow.

## The WDK content root, and issue #15

The WDK content root is the exception to "the toolset reports it", because a WDK can arrive
in a project instead of on the machine:
`Microsoft.Windows.WDK.<arch>.<version>\c`, restored by nuget, mirrors a WDK root. It is
what [BuildTools issue #15](https://github.com/HollisTech/BuildTools/issues/15) is about -
a nuget WDK is per-project and version-specific, and a skew between the restored package
and what a build references leaves paths that look present and do not resolve.

`wdk-build` does not help here: it accepts `WDKContentRoot` when the value is *a directory*
and validates nothing else (`wdk-build-0.6.0/src/utils.rs`, `detect_wdk_content_root`), so
a header-less root is accepted there and fails later inside bindgen. So every candidate is
validated first - `Include\<version>\km` (or `um`) and `Lib\<version>` must exist - and the
rules run in this order:

1. `-wdkContentRoot`, when given;
2. the `WDKContentRoot` environment variable, when set;
3. the project's nuget WDK packages, `<projectPath>\packages\Microsoft.Windows.WDK.*\c`
   then `<projectPath>\..\packages\...`, preferring the package for `-architecture` and
   then the newest;
4. the SDK root the toolset selected (`WindowsSdkDir`);
5. the `KitsRoot10` registry value.

A nuget package that is present and does not resolve is an **error naming the package**,
not a reason to fall back to the machine's installed WDK: falling back would build the
driver against a different servicing, silently, which is the failure the issue describes.
Rules 1 and 2 are treated the same way - a path someone named deliberately fails by name
rather than being ignored.

```text
ERROR: the project has WDK nuget package(s) that do not resolve: Microsoft.Windows.WDK.x64.10.0.26100.1 does not resolve
'...\c\Include\<version>\km|um' (a Windows SDK or a header-less tree is not a WDK root). A nuget-based WDK is
per-project and version-specific (BuildTools issue #15), and falling back to the machine's installed WDK would
build against a different servicing, so this stops here. Restore the package so its c\Include\<version>\km and
c\Lib\<version> trees exist (nuget restore), or pass -wdkContentRoot.
```

## Paramaters

### `-toolset`


The toolchain hint - where the MSVC and SDK toolchain is. One of "EWDK", "VS2026",
"VS2022", "VS2019", "VS2017", "VS2015", the set [build](build.md) documents. The
default is "VS2026": the cargo path is not an EWDK consumer, and VS2026 is the toolset
the driver repository's workflows pin.


| | |
|---|---|
| Type: | String |
| DefaultValue: | VS2026 |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 1 |
| Required: | false |


### `-libclangPath`


A directory holding libclang.dll, or the dll itself. Validated, and used in preference
to any resolution.


| | |
|---|---|
| Type: | String |
| DefaultValue: | None |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 2 |
| Required: | false |


### `-sdkToolsPath`


A directory holding certmgr.exe and signtool.exe. Validated, and used in preference to
any resolution.


| | |
|---|---|
| Type: | String |
| DefaultValue: | None |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 3 |
| Required: | false |


### `-wdkContentRoot`


A WDK content root: the folder holding `Include\<version>\km` and `Lib\<version>`.
Validated, and used in preference to any resolution. The `WDKContentRoot` environment
variable is honoured the same way, so an environment that already named a root is not
re-guessed - and is an error when it does not resolve.


| | |
|---|---|
| Type: | String |
| DefaultValue: | None |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 4 |
| Required: | false |


### `-projectPath`


The project directory whose restored WDK nuget packages are candidates for the content
root. Defaults to the current directory; its parent is searched as well, because the cargo
workspace is often `<repo>\rust` while `packages\` is at the repository root.


| | |
|---|---|
| Type: | String |
| DefaultValue: | . |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 5 |
| Required: | false |


### `-architecture`


`x64` or `arm64`: which nuget WDK package to prefer when the project has restored more
than one. Default is `x64`.


| | |
|---|---|
| Type: | String |
| DefaultValue: | x64 |
| ParameterValue: | x64, arm64 |
| PipelineInput: | false |
| Position: | 6 |
| Required: | false |


### `-githubEnv`


Writes the resolved values where later CI steps can see them: `LIBCLANG_PATH` and
`WDKContentRoot` into `$env:GITHUB_ENV`, the signing tools directory into
`$env:GITHUB_PATH`. Requires GitHub Actions' own environment files, and fails by name
when they are absent, because a silently unwritten variable would be a green step with no
effect.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |

## Examples

### Example 1

```PowerShell
.\cargoEnv.ps1 -toolset VS2026
Reports which toolchain the hint resolves to, the libclang directory, the SDK tools
directory and the WDK content root, and exports all three in the session.
build.ps1 does exactly this when it is given -toolset with -buildSystem cargo.
```

### Example 2

```PowerShell
.\cargoEnv.ps1 -toolset VS2026 -githubEnv
The CI form: the same resolution, written to GITHUB_ENV and GITHUB_PATH for the build,
test and lint steps that follow.
```

### Example 3

```PowerShell
.\cargoEnv.ps1 -toolset VS2026 -projectPath C:\src\driver -architecture arm64
Resolve against an ARM64 project's restored WDK package rather than the x64 one, without
changing this directory.
```
