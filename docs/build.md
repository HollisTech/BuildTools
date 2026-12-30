# build

Build a Visual Studio solution or project using the specified environment. 

## Syntax
```PowerShell
build.ps1 [[-jsonFile] <String>] [[-projectRootPath] <String>] [[-htsToolsPath] <String>] [[-toolset] <String>] [[-projectPath] <String>] [[-projectName] <String>] [[-target] <String>] [[-configurations] <String[]>] [[-platforms] <String[]>] [[-properties] <String[]>] [[-logDir] <String>] [[-consoleLogLevel] <String>] [[-buildNumber] <Int32>] [[-wrapper] <String>] [[-codeqlHome] <String>] [[-codeqlCli] <String>] [[-codeqlVersion] <String>] [[-codeqlPacks] <String[]>] [[-codeqlDvlExe] <String>] [[-codeqlJsonFile] <String>] [[-codeqlSuite] <String>] [[-codeqlOutputDir] <String>] [[-codeqlDbDir] <String>] [[-codeqlJobs] <Int32>] [[-codeqlProjectFile] <String>] [[-codeqlDriverName] <String>] [-codeql] [-installCodeQL] [-dvl] [-codeqlFailOnResults] [-detailedSummary] [-noNugetRestore] [-help] [<CommonParameters>]
```
## Description

This script automates the process of building Visual Studio solutions or projects.
It supports multiple Visual Studio versions, build configurations, and platforms.
The script can also read parameters from a JSON file. All build output is logged.

## Examples


###  Example 1 
```PowerShell
.\build.ps1 
Builds the project or solution located in the current directory using the default toolset (EWDK), 
with the "Release" configuration and "x64" platform.
```













###  Example 2 
```PowerShell
.\build.ps1 -toolset "VS2022" 
Builds the project or solution located in the current directory using Visual Studio 2022, 
with the "Release" configuration and "x64" platform.
```













###  Example 3 
```PowerShell
.\build.ps1 -jsonFile "buildParams.json"
Builds the project using parameters specified in the "buildParams.json" file.
The json file format expected is a simple key-value pair structure. 
The keys should match the parameter names of this script.
```




###  Example 4 
```PowerShell
.\build.ps1 -toolset "VS2022" -codeql -codeqlSuite recommended -dvl
Rebuilds the project or solution in the current directory, runs the CodeQL
driver "recommended" query suite over it, writes the SARIF results under
./logs/codeql, and creates a driver verification log from them.
```












## Paramaters

### `-jsonFile`


Path to a JSON file containing parameter values. If provided, the script will
use the values from the JSON file to override default or explicitly set parameters.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 1 |
| Required: | false |


### `-projectRootPath`


The root directory of the project. This is used to determine the location of
build tools and logs if not explicitly specified.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 2 |
| Required: | false |


### `-htsToolsPath`


The path to the build tools directory. If not specified, it defaults to 
"$projectRootPath/BuildTools".


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 3 |
| Required: | false |


### `-toolset`


Specifies the Visual Studio toolset to use for the build. Valid options are:
"EWDK", "VS2026" "VS2022", "VS2019", "VS2017", "VS2015". Default is "EWDK".


| | |
|---|---|
| Type: | String |
| DefaultValue: | EWDK |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 4 |
| Required: | false |


With `-buildSystem cargo` it is the toolchain hint. The cargo build does not use this
toolset's compiler - the project's `rust-toolchain.toml` pins that - it uses the toolset to
locate the components cargo does not supply: libclang for bindgen, the SDK signing tools
cargo-wdk signs the package with, and the WDK content root wdk-build reads headers and
libraries from. Name a toolset and the build resolves them and reports the rule that
answered each; leave it at the `EWDK` default and the environment you launched in is used
as it is, because an EWDK supplies an MSBuild environment and no Visual Studio environment
script. [cargoEnv](cargoEnv.md) is that resolution, runnable on its own.


### `-projectPath`


The directory where the MSBuild project file to be built is located. Defaults to the current directory.


| | |
|---|---|
| Type: | String |
| DefaultValue: | . |
| ParameterValue: | String |
| PipelineInput: | true (ByValue) |
| Position: | 5 |
| Required: | false |


### `-projectName`


The name of the MSBuild project file to be built. If not specified, the script
will attempt to find the first MSBuild-compatible project file in the projectPath.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 6 |
| Required: | false |


### `-target`


The build target to execute. Default is "Build".


| | |
|---|---|
| Type: | String |
| DefaultValue: | Build |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 7 |
| Required: | false |


### `-configurations`


An array of build configurations to be built (e.g., "Release", "Debug"). 
Default is "Release". Use "all" to build both "Release" and "Debug".


| | |
|---|---|
| Type: | String[] |
| DefaultValue: | Release |
| ParameterValue: | String[] |
| PipelineInput: | false |
| Position: | 8 |
| Required: | false |


### `-platforms`


An array of build platforms to be built (e.g., "x64", "x86"). Default is "x64".
Use "all" to build for all supported platforms.


| | |
|---|---|
| Type: | String[] |
| DefaultValue: | x64 |
| ParameterValue: | String[] |
| PipelineInput: | false |
| Position: | 9 |
| Required: | false |


### `-properties`


An array of arbitrary build properties in the format "name=value" to be passed to MSBuild.


| | |
|---|---|
| Type: | String[] |
| DefaultValue: | @() |
| ParameterValue: | String[] |
| PipelineInput: | false |
| Position: | 10 |
| Required: | false |


### `-logDir`


The directory path where build log files will be stored. If not specified, it defaults to
"$projectRootPath/logs" or "./logs" if projectRootPath is not set.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 11 |
| Required: | false |


### `-consoleLogLevel`


Specifies the verbosity of the console log output from MSBuild. Valid options are:
"Quiet", "Normal", "Verbose". Default is "Quiet".


| | |
|---|---|
| Type: | String |
| DefaultValue: | Quiet |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 12 |
| Required: | false |


### `-buildNumber`


The build number for this build. This is passed as an MSBuild property named 'BuildNumber'.
Default is 0.


| | |
|---|---|
| Type: | Int32 |
| DefaultValue: | -1 |
| ParameterValue: | Int32 |
| PipelineInput: | false |
| Position: | 13 |
| Required: | false |


### `-wrapper`


A wrapper command or script to be used. The wrapper will be passed the MSBuild command line.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | 14 |
| Required: | false |


### `-codeql`



Switch to run CodeQL static analysis of the driver source code as part of the
build. The build is handed to 'codeql database create' as the build command,
so the CodeQL C/C++ extractor observes the compilation, and the resulting
database is then analyzed into a SARIF file under the log directory.

The toolset (and so the compiler) is unchanged: this is a build option, not
a separate build. Because the extractor only sees compilation that happens
while the database is created, the target defaults to Rebuild when this
switch is used, and Release is strongly preferred over Debug.

The CodeQL CLI is looked for in -codeqlCli, then -codeqlHome, then the
CODEQL_HOME environment variable, then C:\codeql-home. Use -installCodeQL to
download the CLI and the driver query packs if they aren't present yet.
See [codeql](codeql.md), and
https://learn.microsoft.com/en-us/windows-hardware/drivers/devtest/static-tools-and-codeql.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlHome`



The directory holding the CodeQL CLI, for example C:\codeql-home.
Default is $env:CODEQL_HOME, or C:\codeql-home.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlCli`



The path to a specific codeql.cmd to use, overriding -codeqlHome.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlVersion`



The CodeQL CLI version to download when -installCodeQL is used. Default is
the version from the codeql.json tooling description, else 2.25.5.


| | |
|---|---|
| Type: | String |
| DefaultValue: | 2.25.5 |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlPacks`



Every CodeQL query pack the analysis needs, as 'name[@version]' entries:
the driver pack and the C/C++ query pack its suites reference by name.
Default is the pair from codeql.json, else the pair released with the
WHCP_26H1 / main branch, microsoft/windows-drivers@1.10.0 and
microsoft/cpp-queries@0.0.5. Versions must be ones paired with
-codeqlVersion in the Microsoft version matrix.

Both packs have to be named. The driver pack declares
microsoft/cpp-queries as a dependency (^0.0.5 in its qlpack.yml), but the
CLI does not resolve a pack's declared dependencies when it downloads it,
and the driver suites reference the cpp-queries pack by name, so a machine
installed with only the driver pack fails to resolve any driver suite:

    A fatal error occurred: The QL pack 'microsoft/cpp-queries@0.0.5' which
    is referenced from ..../windows-driver-suites/mustfix.qls cannot be found.


| | |
|---|---|
| Type: | String[] |
| DefaultValue: | microsoft/windows-drivers@1.10.0, microsoft/cpp-queries@0.0.5 |
| ParameterValue: | String[] |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlDvlExe`



The path to dvl.exe, used to create the driver verification log with -dvl.
Default is the dvl.exe of the installed WDK.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlJsonFile`



The codeql.json that describes the three CodeQL components - the CLI, the
query packs, and dvl.exe. Default is "<projectRootPath>\codeql.json" when
that exists, else "<htsToolsPath>\codeql.json", so a project can pin its own
toolchain and otherwise inherit the versions the tools were tested with. An
explicitly passed parameter overrides the file; see [codeql](codeql.md).


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlSuite`



The query suite to run: "recommended" (default), "mustrun", "mustfix", or
the path to a .qls file. mustrun is the suite WHCP certification requires;
mustfix is the subset that must be clean to pass. Because the queries can
produce false positives, failures do not fail the build unless
-codeqlFailOnResults is specified.


| | |
|---|---|
| Type: | String |
| DefaultValue: | recommended |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlOutputDir`



The directory for the CodeQL SARIF files and driver verification logs.
Default "$logDir/codeql".


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlDbDir`



The directory the CodeQL databases are created in. Default
"$env:LOCALAPPDATA/hts-codeql", outside the source tree, because a database
per configuration and platform is several hundred MB and is an artifact
rather than source. Note this does not avoid the msbuild Clean warning below:
the CodeQL compiler tracer records its own build-tracer.log as a build
output, so a later Rebuild's Clean tries to delete that file while the
running extractor holds it open, wherever the database lives. Add

    "Microsoft\\.CppClean\\.targets.*build-tracer\\.log.*being used by another process"

to allowedWarnings in the project's allowed-warnings.json, which is the
supported way to keep a known-benign warning from failing the build.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlJobs`



The number of threads for the CodeQL import and query evaluation, passed to
the CodeQL CLI as -j. Default 0, which uses one thread per core.


| | |
|---|---|
| Type: | Int32 |
| DefaultValue: | 0 |
| ParameterValue: | Int32 |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlProjectFile`



The driver project (.vcxproj) that the analysis belongs to, used when
generating a driver verification log. Default is the project file when
-projectName is a .vcxproj, otherwise the first .vcxproj with a sibling
.inf or .inx file under -projectPath.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlDriverName`



The driver name used in the driver verification log, without the .sys or
.dll extension. Default is the TargetName of -codeqlProjectFile.


| | |
|---|---|
| Type: | String |
| ParameterValue: | String |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-installCodeQL`



Switch to download and install the CodeQL CLI and any missing query packs
instead of failing when they are not present.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-dvl`



Switch to also create a driver verification log (DVL) from the SARIF
results, using the dvl.exe shipped with the WDK/eWDK. The DVL is what the
HLK Static Tools Logo test parses, and is required for WHCP certification.
Only meaningful with -codeql.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-codeqlFailOnResults`



Switch to fail the build when CodeQL reports any finding. Without it CodeQL
findings are reported but informational, because the driver query suites
contain checks that can report false positives.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-detailedSummary`


Switch to generate a detailed summary of the MSBuild process.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-noNugetRestore`


Switch to skip the NuGet package restore step. 
If not specified, NuGet packages will be restored if a packages.config file is found in the projectPath.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


### `-buildSystem`


Which build system drives the project: `cargo`, `msbuild`, or - when it is not
given at all - the one the directory unambiguously implies.

When `-buildSystem` is omitted, an MSBuild project (`*.sln`, `*.proj`,
`*.vcxproj`, `*.csproj`) in `-projectPath` means msbuild, and a directory with
no MSBuild project at all but a `Cargo.toml` means cargo; the run logs
`build system: cargo (inferred: ...)` so an inferred build is never silent. A
directory holding **both** kinds of project stays msbuild unless
`-buildSystem cargo` is passed, so a mixed tree is never resolved by directory
order. Naming the build system always wins, including `-buildSystem msbuild` in
a Rust-only directory, which is refused rather than quietly switched.


| | |
|---|---|
| Type: | String |
| DefaultValue: | msbuild (or the inferred build system, see above) |
| ParameterValue: | msbuild, cargo |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


`cargo` builds a Rust driver package with `cargo wdk`. The framework's
parameters keep their meaning and are translated, not passed through:
`-configurations Release|Debug` becomes `--profile release|dev`,
`-platforms x64|ARM64` becomes `--target-arch amd64|arm64`, and `-target
Build|Rebuild|Clean` becomes `cargo wdk build`, `cargo wdk clean`, or
clean-then-build. `-toolset` is the toolchain hint that locates the components
cargo does not supply (see `-toolset` above). Concepts cargo does not have are
refused by name - with a non-zero exit and no cargo invocation - rather than
silently ignored: `-properties`, `-platforms x86|Win32`, and `-codeql`/`-dvl`. See
"Rust (cargo) builds" below.

### `-buildArgs`


Extra arguments appended to `cargo wdk build`, for example `--locked`.


| | |
|---|---|
| Type: | String[] |
| DefaultValue: | none |
| ParameterValue: | any `cargo wdk build` flag |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


This is the cargo path's escape hatch, because `-properties` is an MSBuild
concept and is refused. cargo-wdk rejects flags it does not know, so a typo
fails the build instead of being dropped.

### `-libclangPath`


The path to libclang, for the Rust path's bindgen step.


| | |
|---|---|
| Type: | String |
| DefaultValue: | none |
| ParameterValue: | a directory holding libclang.dll, or the dll |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


When specified it is validated before cargo runs, so a wrong path fails with a
message naming this parameter instead of surfacing as a bindgen panic
(`Unable to find libclang: "couldn't find any valid shared libraries matching:
['clang.dll', 'libclang.dll']..."`), and it is then exported as `LIBCLANG_PATH`
for the build itself. When it is not specified, the directory comes from
`-toolset` resolution - [cargoEnv](cargoEnv.md) - if a toolset was named, and is
otherwise left exactly as the environment set it. The C++ path does not need it.

### `-noCargoWdkInstall`


Refuse, by name, when `cargo wdk` does not resolve, instead of installing it.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |


The cargo path checks for the `wdk` subcommand before it builds, and where it
comes from decides what happens next: cargo-wdk on `PATH`, or a project alias
(tests/buildtest-rust aliases `wdk` onto `cargo run` to stay hermetic), is
used as it is. When neither answers, the build installs the pinned
`cargo-wdk` 0.2.0 with `cargo install cargo-wdk --version 0.2.0 --locked` and
continues, so a first cargo build on a machine without cargo-wdk builds instead
of stopping to print a command. `-noCargoWdkInstall` turns that into one named
failure instead - for a machine that must not reach crates.io - and names the
same command.

### `-help`


Switch to display detailed help for this script.


| | |
|---|---|
| Type: | SwitchParameter |
| DefaultValue: | False |
| ParameterValue: | SwitchParameter |
| PipelineInput: | false |
| Position: | named |
| Required: | false |

## Rust (cargo) builds

`-buildSystem cargo` builds a Rust workspace through the same framework as an MSBuild
solution: the same `-configurations`/`-platforms` vocabulary, the same three log files, the
same `allowed-warnings.json` policy, the same exit contract, and the package `cargo wdk`
produces staged into `bin/<Configuration>/<Platform>/<name>/`. The compiler is the
project's own `rust-toolchain.toml` - nothing here selects one.

**What cargo does not ship.** The package is produced by `cargo wdk`, so `cargo-wdk` has to
be available; the build checks for it and installs the pinned 0.2.0 when nothing answers
(see `-noCargoWdkInstall`). Three more inputs come from a toolchain: libclang for bindgen,
`certmgr.exe`/`signtool.exe` for the signing `cargo-wdk` does, and the WDK content root the
headers and libraries are read from. **`-toolset` is the one parameter that says where to
look**:

```powershell
.\BuildTools\build.ps1 -buildSystem cargo -toolset VS2026 -buildNumber 84
```

The build resolves those three inputs from the named toolset, reports the rule that answered
each, and exports `LIBCLANG_PATH`, `WDKContentRoot` and the signing tools directory for the
cargo process it starts. Without `-toolset` the environment is used exactly as inherited,
which is what a developer prompt and CI that sets its own variables want.
[cargoEnv](cargoEnv.md) documents the rules and runs standalone when you need the answers
in your own shell or in `GITHUB_ENV`.

**Refused, by name.** `-properties`, `-platforms x86`, and `-codeql`/`-dvl` exit non-zero
before anything runs, because cargo has no equivalent and a build of nothing must never read
as success. The nine-element contract those refusals belong to - and what its test fixture
covers, and what it cannot - is maintainer documentation:
[internal/cargo-contract.md](internal/cargo-contract.md).

**Example.**

```powershell
# Release/x64 through the framework, toolchain located from VS2026:
.\BuildTools\build.ps1 -buildSystem cargo -toolset VS2026 -configurations Release -platforms x64 -buildNumber 84

# clean rebuild, environment as inherited:
.\BuildTools\build.ps1 -buildSystem cargo -target Rebuild

# refused, by name, before anything runs:
.\BuildTools\build.ps1 -buildSystem cargo -codeql
# ERROR: -codeql and -dvl are refused with -buildSystem cargo: ...
```

Run `./tests/test-rust.ps1` to check the contract on a machine with nothing installed
but the Rust toolchain; it prints one line per assertion, writes
`tests/cargo-contract-results.json`, and exits non-zero if any row fails.
