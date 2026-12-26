# cargoEnv

Resolves the toolchain environment the cargo (Rust) build path needs. 

## Syntax
```PowerShell
cargoEnv.ps1 [[-toolset] <String>] [[-libclangPath] <String>] [[-sdkToolsPath] <String>] [-githubEnv] [<CommonParameters>]
```
## Description

A cargo build starts from no Visual Studio environment at all, but two of its inputs
live in one: libclang.dll, because wdk-sys and htsvsp-abi run bindgen and bindgen
aborts without it, and certmgr.exe/signtool.exe, because cargo-wdk signs the package
it produces.

Neither is assumed to be at a particular path. The caller names a toolset - the same
hint [build](build.md) and [wdkEnv](wdkEnv.md) take - and this script evaluates that
toolset's own environment script. Every directory it then searches is one the
toolchain reports about itself: VCToolsInstallDir, WindowsSdkDir/WindowsSDKVersion,
and PATH as the environment script leaves it. Anything found by searching is reported
as such, with the directories that were tried, so a failure says what was looked for
and where.

The script changes no build behaviour: it resolves, validates and reports. The cargo
build takes the result through `-libclangPath` or `LIBCLANG_PATH`.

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


### `-githubEnv`


Writes the resolved values where later CI steps can see them: `LIBCLANG_PATH` into
`$env:GITHUB_ENV`, the signing tools directory into `$env:GITHUB_PATH`. Requires GitHub
Actions' own environment files, and fails by name when they are absent, because a
silently unwritten variable would be a green step with no effect.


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
Reports which toolchain the hint resolves to, the libclang directory and the SDK tools
directory, and exports LIBCLANG_PATH in the session.
```

### Example 2

```PowerShell
.\cargoEnv.ps1 -toolset VS2026 -githubEnv
The CI form: the same resolution, written to GITHUB_ENV and GITHUB_PATH for the build,
test and lint steps that follow.
```
