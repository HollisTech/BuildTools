<#

.SYNOPSIS
    Build a Visual Studio solution or project using the specified environment.

.DESCRIPTION
    This script automates the process of building Visual Studio solutions or projects.
    It supports multiple Visual Studio versions, build configurations, and platforms.
    The script can also read parameters from a JSON file. All build output is logged.

.PARAMETER jsonFile
    Path to a JSON file containing parameter values. If provided, the script will
    use the values from the JSON file to override default or explicitly set parameters.

.PARAMETER projectRootPath
    The root directory of the project. This is used to determine the location of
    build tools and logs if not explicitly specified.

.PARAMETER htsToolsPath
    The path to the build tools directory. If not specified, it defaults to 
    "$projectRootPath/BuildTools".

.PARAMETER toolset
    Specifies the Visual Studio toolset to use for the build. Valid options are:
    "EWDK", "VS2026" "VS2022", "VS2019", "VS2017", "VS2015". Default is "EWDK".

    With -buildSystem cargo it is the toolchain hint. The cargo build does not use
    this toolset's compiler (the project's rust-toolchain.toml pins that); it uses
    the toolset to locate the components cargo does not supply - libclang for
    bindgen, the SDK signing tools cargo-wdk signs with, and the WDK content root
    wdk-build reads headers and libraries from. Name a toolset and the build
    resolves those itself and reports the rule that answered each; leave it at the
    EWDK default and the environment you launched in is used as it is, because an
    EWDK supplies an MSBuild environment and no Visual Studio environment script.

.PARAMETER projectPath
    The directory where the MSBuild project file to be built is located. Defaults to the current directory.

.PARAMETER projectName
    The name of the MSBuild project file to be built. If not specified, the script
    will attempt to find the first MSBuild-compatible project file in the projectPath.

.PARAMETER target
    The build target to execute. Default is "Build".

.PARAMETER configurations
    An array of build configurations to be built (e.g., "Release", "Debug"). 
    Default is "Release". Use "all" to build both "Release" and "Debug".

.PARAMETER platforms
    An array of build platforms to be built (e.g., "x64", "x86"). Default is "x64".
    Use "all" to build for all supported platforms.

.PARAMETER properties
    An array of arbitrary build properties in the format "name=value" to be passed to MSBuild.

.PARAMETER logDir
    The directory path where build log files will be stored. If not specified, it defaults to
    "$projectRootPath/logs" or "./logs" if projectRootPath is not set.

.PARAMETER consoleLogLevel
    Specifies the verbosity of the console log output from MSBuild. Valid options are:
    "Quiet", "Normal", "Verbose". Default is "Quiet".

.PARAMETER buildNumber
    The build number for this build. This is passed as an MSBuild property named 'BuildNumber'.
    Default is 0.

.PARAMETER wrapper
    A wrapper command or script to be used. The wrapper will be passed the MSBuild command line.

.PARAMETER detailedSummary
    Switch to generate a detailed summary of the MSBuild process.

.PARAMETER noNugetRestore
    Switch to skip the NuGet package restore step. 
    If not specified, NuGet packages will be restored if a packages.config file is found in the projectPath.

.PARAMETER codeql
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
    See docs/codeql.md, and
    https://learn.microsoft.com/en-us/windows-hardware/drivers/devtest/static-tools-and-codeql.

    Expect one msbuild warning from the second Rebuild on - see -codeqlDbDir -
    and allow it in the project's allowed-warnings.json, which docs/codeql.md
    shows. The default -target of Rebuild is what makes it appear.

    CodeQL's own output goes to "$logDir\CodeQL_<config>_<platform>.log", not to
    the build console: it narrates every step and every query it evaluates.

.PARAMETER codeqlHome
    The directory holding the CodeQL CLI, for example C:\codeql-home.
    Default is $env:CODEQL_HOME, or C:\codeql-home.

.PARAMETER codeqlCli
    The path to a specific codeql.cmd to use, overriding -codeqlHome.

.PARAMETER codeqlVersion
    The CodeQL CLI version to download when -installCodeQL is used. Default is
    the version from the codeql.json tooling description, else 2.25.5.

.PARAMETER codeqlPacks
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

.PARAMETER codeqlDvlExe
    The path to dvl.exe, used to create the driver verification log with -dvl.

    Without it, dvl.exe is searched for, in this order: the project's WDK nuget
    packages, "<-projectPath or -projectRootPath>\packages\
    Microsoft.Windows.WDK.<arch>.<version>\c\tools\dvl\dvl.exe", matching the
    platform being built and newest version first; then the WDK installed on the
    machine, "%ProgramFiles(x86)%\Windows Kits\10\Tools\dvl\dvl.exe". A nuget
    build - and a CI runner, which has no installed WDK - only has the former,
    which is also the WDK the driver was built against.

.PARAMETER codeqlJsonFile
    The codeql.json that describes the three CodeQL components - the CLI, the
    query packs, and dvl.exe. Default is "<projectRootPath>\codeql.json" when
    that exists, else "<htsToolsPath>\codeql.json", so a project can pin its own
    toolchain and otherwise inherit the versions the tools were tested with. An
    explicitly passed parameter overrides the file; see docs/codeql.md.

.PARAMETER codeqlSuite
    The query suite to run: "recommended" (default), "mustrun", "mustfix", or
    the path to a .qls file. mustrun is the suite WHCP certification requires;
    mustfix is the subset that must be clean to pass. Because the queries can
    produce false positives, failures do not fail the build unless
    -codeqlFailOnResults is specified.

.PARAMETER codeqlOutputDir
    The directory for the CodeQL SARIF files and driver verification logs.
    Default "$logDir/codeql".

.PARAMETER codeqlDbDir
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

.PARAMETER codeqlJobs
    The number of threads for the CodeQL import and query evaluation, passed to
    the CodeQL CLI as -j. Default 0, which uses one thread per core.

.PARAMETER codeqlProjectFile
    The driver project (.vcxproj) that the analysis belongs to, used when
    generating a driver verification log. Default is the project file when
    -projectName is a .vcxproj, otherwise the first .vcxproj with a sibling
    .inf or .inx file under -projectPath.

.PARAMETER codeqlDriverName
    The driver name used in the driver verification log, without the .sys or
    .dll extension. Default is the TargetName of -codeqlProjectFile.

.PARAMETER installCodeQL
    Switch to download and install the CodeQL CLI and any missing query packs
    instead of failing when they are not present.

.PARAMETER dvl
    Switch to also create a driver verification log (DVL) from the SARIF
    results, using the dvl.exe shipped with the WDK/eWDK. The DVL is what the
    HLK Static Tools Logo test parses, and is required for WHCP certification.
    Only meaningful with -codeql.

.PARAMETER codeqlFailOnResults
    Switch to fail the build when CodeQL reports any finding. Without it CodeQL
    findings are reported but informational, because the driver query suites
    contain checks that can report false positives.

.PARAMETER buildSystem
    Which build system drives the project: "msbuild" or "cargo". When it is not
    specified, the directory decides, and only when the answer is unambiguous:
    an MSBuild project (*.sln/*.proj/*.vcxproj/*.csproj) means msbuild,
    historical behaviour, and no MSBuild project at all but a Cargo.toml means
    cargo. A directory holding both stays msbuild unless -buildSystem cargo is
    passed, so a mixed tree never resolves by directory order. The inference is
    printed as "build system: cargo (inferred: ...)", so a run never builds a
    project it did not name without saying so.

    "msbuild" is the historical behaviour and is unchanged. "cargo" builds a
    Rust project with `cargo wdk`: -configurations maps to --profile
    (Release|Debug -> release|dev), -platforms maps to --target-arch
    (x64|ARM64 -> amd64|arm64), and -target maps to `cargo wdk build`,
    `cargo wdk clean`, or clean-then-build. -toolset is the cargo path's
    toolchain hint and locates the components cargo does not supply (see
    -toolset above), so it is accepted, not refused. Concepts cargo does not
    have are refused by name rather than ignored: -properties, -platforms
    x86|Win32, and -codeql/-dvl. The version files come from the same
    MSBuild path uses, the same three log files are written, and the package
    cargo-wdk produces is staged into bin/<configuration>/<platform>/<name>/.

    See docs/internal/cargo-contract.md for the C1-C9 contract.

.PARAMETER buildArgs
    Extra arguments appended to `cargo wdk build`, for example
    -buildArgs "--locked". This is the cargo path's escape hatch; -properties
    is the MSBuild equivalent and is refused in cargo mode. cargo-wdk rejects
    flags it does not know, so a typo fails the build rather than being
    silently dropped.

.PARAMETER libclangPath
    The path to libclang (a directory holding libclang.dll, or the dll
    itself), for the Rust path's bindgen step. When specified it is validated
    before cargo runs, so a wrong path fails with a message naming this
    parameter instead of as a bindgen panic. When not specified, the directory
    comes from -toolset resolution (docs/cargoEnv.md) if a toolset was named,
    and is otherwise left exactly as the environment set it.

.PARAMETER noCargoWdkInstall
    Switch to refuse, by name, when the cargo path's `cargo wdk` subcommand is
    absent, instead of installing it. By default the cargo path installs the
    pinned cargo-wdk (0.2.0, the version the cargo contract was checked against)
    with `cargo install cargo-wdk --version 0.2.0 --locked`, so a first cargo
    build on a machine without cargo-wdk builds instead of stopping to print
    the command a reader has to type. A project that aliases `wdk` - the way
    tests/buildtest-rust impersonates cargo-wdk - counts as present and
    nothing is installed.

.PARAMETER help
    Switch to display detailed help for this script.

.EXAMPLE    
    .\build.ps1 
    Builds the project or solution located in the current directory using the default toolset (EWDK), 
    with the "Release" configuration and "x64" platform.

.EXAMPLE
    .\build.ps1 -toolset "VS2022" 
    Builds the project or solution located in the current directory using Visual Studio 2022, 
    with the "Release" configuration and "x64" platform.

.EXAMPLE
    .\build.ps1 -jsonFile "buildParams.json"
    Builds the project using parameters specified in the "buildParams.json" file.
    The json file format expected is a simple key-value pair structure. 
    The keys should match the parameter names of this script.

.EXAMPLE
    .\build.ps1 -toolset "VS2022" -codeql -codeqlSuite recommended -dvl
    Rebuilds the project or solution in the current directory, runs the CodeQL
    driver "recommended" query suite over it, writes the SARIF results under
    ./logs/codeql, and creates a driver verification log from them.

.NOTES
    - Ensure that the required Visual Studio toolset is installed and accessible.
    - The script assumes it is located in its repository directory, and uses, at minimum buildfuncs.psm1.
    - Configuring this repository as a submodule in your project is the simple way to use this script.
    - Specifying the EWDK toolset will use the first mounted EWDK volume found, 
      unless the environment variable EWDKRoot is set. The path set in EWDKRoot will be used instead.
    - This script is intended for use in a Windows environment with Powershell 7 or later. 
      It may or may not work correctly in earlier versions of Powershell.
    - CodeQL databases and SARIF files are written under the log directory. Point
      -codeqlOutputDir somewhere outside the source tree when the logs directory
      is not a good place for large artifacts.
#>

[CmdletBinding()]
param(
    # use this json file to set parameter values.
    [string] $jsonFile = $null,
    # the root directory for the project
    [string] $projectRootPath = $null,
    # the psth to the build tools
    [string] $htsToolsPath = $null,
    <#
    Which visual studio tools to use. 
    Specify one of "EWDK","VS2026","VS2022","VS2019","VS2017","VS2015".
    Default EWDK.
    #>
    [ValidateSet("EWDK","VS2026","VS2022","VS2019","VS2017","VS2015")]
    [string]$toolset="EWDK",
    # the directory where the msbuild project file to be built is located
    [Parameter(ValueFromPipeline)]    
    [string]$projectPath=".",
    # the name of the msbuild project file to be built
    [string]$projectName=$null,
    # the build target
    [string]$target="Build",
    # an array of build configurations to be built.
    [string[]]$configurations="Release",
    # an array of build platforms to be built
    [string[]]$platforms="x64",
    # an array of arbitrary build property (name=value) strings that should be passed to the build
    [string[]]$properties=@(),
    # the directory path for build log files
    [string]$logDir=$null,
    <#
    Verbosity of the console log from msbuild, one of "Quiet","Normal","Verbose".
    Default: "Quiet".
    #>
    [ValidateSet("Quiet","Normal","Verbose")]
    [string]$consoleLogLevel = "Quiet",
    # the build number for this build, set as a msbuild property named 'buildNumber'.
    [int]$buildNumber=-1, 
    # a wrapper command or script, it will be passed the msbuild command line.
    [string]$wrapper=$null,
    # generate an msbuild detailed summary
    [switch]$detailedSummary,
    # don't restore nuget packages.
    [switch]$noNugetRestore,
    # run CodeQL static analysis of the driver source code as part of the build.
    [switch]$codeql,
    # the directory holding the CodeQL CLI, default $env:CODEQL_HOME or C:\codeql-home.
    [string]$codeqlHome=$null,
    # the path to a specific codeql.cmd to use.
    [string]$codeqlCli=$null,
    # the CodeQL CLI version to install with -installCodeQL, default codeql.json else 2.25.5.
    [string]$codeqlVersion=$null,
    # every codeql query pack the analysis needs, 'name[@version]': the driver pack
    # and the C/C++ pack its suites reference. default codeql.json, else the pair.
    [string[]]$codeqlPacks=$null,
    # the path to dvl.exe, default the installed WDK's.
    [string]$codeqlDvlExe=$null,
    # the codeql.json tooling description, default <projectRootPath> or <htsToolsPath>.
    [string]$codeqlJsonFile=$null,
    # the codeql query suite to run: recommended, mustrun, mustfix, or a .qls path.
    [string]$codeqlSuite="recommended",
    # the directory for codeql sarif output and driver verification logs, default "$logDir/codeql".
    [string]$codeqlOutputDir=$null,
    # the directory the codeql databases are created in, default "$env:LOCALAPPDATA/hts-codeql".
    [string]$codeqlDbDir=$null,
    # threads for the codeql import and query evaluation, 0 uses one per core.
    [int]$codeqlJobs=0,
    # the driver .vcxproj the analysis belongs to, used for the driver verification log.
    [string]$codeqlProjectFile=$null,
    # the driver name used in the driver verification log, without extension.
    [string]$codeqlDriverName=$null,
    # install the CodeQL CLI and any missing query packs instead of failing.
    [switch]$installCodeQL,
    # also create a driver verification log from the codeql sarif results.
    [switch]$dvl,
    # fail the build when codeql reports any result.
    [switch]$codeqlFailOnResults,
    # which build system drives the project: "msbuild", "cargo", or neither and
    # let the directory decide when the answer is unambiguous (see the
    # build-system resolution below).
    [ValidateSet("msbuild","cargo")]
    [string]$buildSystem="msbuild",
    # extra arguments appended to 'cargo wdk build'.
    [string[]]$buildArgs=@(),
    # the path to libclang (dir or dll), validated before cargo runs.
    [string]$libclangPath=$null,
    # refuse, by name, when 'cargo wdk' is absent instead of installing the pinned cargo-wdk.
    [switch]$noCargoWdkInstall,
    # invoke help for this script.
    [switch]$help
)
Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'

<#
    Whether the caller named the build system, as opposed to taking the default.
    -buildSystem (or the same key in -jsonFile) counts as naming it; the default
    does not, and only then may the directory decide (C3, below).
#>
$buildSystemSpecified = $PSBoundParameters.ContainsKey('buildSystem')

$root = $PSScriptRoot
$buildModule = "$root\buildFuncs.psm1"
Import-Module -Name $buildModule -Force

<#
    A refused run: the reason is named on stdout and the exit code is non-zero.
    A deliberate refusal is control flow, not an exception, so it must not fall
    through to the catch block and print a stack dump - C1, C2 and C9 of the
    cargo contract are all refusals (§2.5.1).
#>
function exit-refused {
    param([Parameter(Mandatory = $true)][string]$Message)
    Write-Output "ERROR: $Message"
    exit 1
}

<#
    The cargo-wdk version the cargo path installs when the wdk subcommand is absent. 0.2.0
    is what the driver repository's workflow pins and what the C1/C8 assertions were checked
    against; --locked installs the transitive set from that release rather than today's.

    One constant, not a parameter: the framework's job is to make the cargo path work the way
    it was validated, and a caller who wants another version can install it themselves - the
    pinned install only runs when nothing answers.
#>
$cargoWdkVersion = '0.2.0'

<#
    C1/C2/C9: the cargo path refuses, by name, everything it does not
    implement, before anything is resolved or built. A refused run exits
    non-zero without invoking cargo, so it can never read as a successful
    build of nothing.

    It is a function rather than an inline block because the build system can be
    inferred after the projectPath is resolved (below), and an inferred cargo
    run has to be refused exactly as an explicit one is - otherwise
    "-properties a=b" would slip through a default invocation.
#>
function Assert-CargoParameters {
    param(
        [string[]]$Properties,
        [string[]]$Platforms,
        [string[]]$Configurations,
        [string]$Target,
        [bool]$CodeQl,
        [bool]$Dvl,
        [string]$Libclang
    )
    if (@($Properties).Count) {
        exit-refused "-properties is an MSBuild concept and is not supported with -buildSystem cargo. Use -buildArgs for cargo flags."
    }
    <#
        -toolset is deliberately NOT refused here: on the cargo path it is the toolchain
        hint that locates libclang, the SDK signing tools and the WDK content root (see the
        -toolset help). It selects no compiler - rust-toolchain.toml does that - so there
        is nothing to refuse, and refusing it was the contradiction between this path and
        the docs.
    #>
    foreach ($p in @($Platforms)) {
        if ("$p" -notin @('x64','ARM64','all')) {
            exit-refused "-platforms $p is not supported with -buildSystem cargo: wdk-build has no $p target, and skipping it silently would report a build of nothing. Use x64, ARM64 or all."
        }
    }
    foreach ($c in @($Configurations)) {
        if ("$c" -notin @('Release','Debug','all')) {
            exit-refused "-configurations $c is not supported with -buildSystem cargo. Use Release, Debug or all."
        }
    }
    if ("$Target" -notin @('Build','Rebuild','Clean')) {
        exit-refused "-target $Target is not supported with -buildSystem cargo. Use Build, Rebuild or Clean."
    }
    if ($CodeQl -or $Dvl) {
        exit-refused "-codeql and -dvl are refused with -buildSystem cargo: the CodeQL C/C++ extractor cannot see Rust, and cargo-wdk offers no hook to hand it a build, so the analysis would report clean on nothing. See docs/internal/cargo-contract.md, C9."
    }
    if (-not [string]::IsNullOrEmpty($Libclang)) {
        if (!(Test-Path $Libclang)) {
            exit-refused "-libclangPath: '$Libclang' does not exist. Point it at the directory holding libclang.dll (or at the dll), because bindgen aborts without it."
        }
    }
}

try
{
    if ($help) { 
        get-help $PSCommandPath -Detailed
        exit 1
    }
    <#
    The cargo refusals and the build-system inference both need the resolved
    projectPath, so they run after it (Assert-CargoParameters and the resolution
    block below), not here. An inferred cargo run is refused exactly like an
    explicit one.
    #>
    if ($jsonFile) {
        if (!(test-path $jsonFile -PathType Leaf)) {
            Write-Error "JSON file: $jsonFile invalid."
            exit 1
        }
        log "using JSON file $jsonFile"
        $params = (Get-Content -Raw $jsonFile) | ConvertFrom-Json
        $ParameterList = (Get-Command -Name $MyInvocation.InvocationName).Parameters
        foreach ($key in  $ParameterList.Keys) {
            if ($params.PSobject.Properties[$key]) {                
                $val = $params.$key
                if ($key -eq 'buildSystem') { $buildSystemSpecified = $true }
                $var = Get-Variable -Name $key 
                $var.value =$val
                log "setting $($var.name) to $val from JSON file"
            } 
        }
    }
    <#
    -properties is refused in cargo mode, but the framework itself appends
    htsToolsDir/projectRootPath to $properties for the MSBuild path just below.
    The refusal must look at what the caller passed, not at what the framework
    adds, so the caller's list is copied here first.
    #>
    $callerProperties = @($properties)
    if (-not [string]::IsNullOrEmpty($projectRootPath)) {
        if ([string]::IsNullOrEmpty($htsToolsPath)) {
            $htsToolsPath = "$projectRootPath/BuildTools"
        }
    
        if (-not ([string]::IsNullOrEmpty($htsToolsPath))) {        
            if (!(test-path $htsToolsPath -PathType Container)) {
                Write-Error "htsToolsPath: $htsToolsPath invalid."
                exit 1
            }
                   
            if (!(test-path $projectRootPath -PathType Container)) {
                Write-Error "projectRootPath: $projectRootPath invalid."
                exit 1
            } 
            $projectRootPath = Convert-Path $projectRootPath
            $htsToolsPath = Convert-Path $htsToolsPath
            $properties += @("htsToolsDir=$htsToolsPath", "projectRootPath=$projectRootPath")
        }
    } 
    if (!(test-path $projectPath -PathType Container)) {
        Write-Error "projectpath: $projectpath invalid."
        exit 1
    }
    $projectPath = Convert-Path $projectPath

    <#
    C3: build-system resolution, then the cargo refusals, in that order.
    -buildSystem wins whenever it was given. When it was not, the directory
    decides, but only when the answer is unambiguous:

      * an MSBuild project is present            -> msbuild (historical)
      * no MSBuild project, a Cargo.toml is there -> cargo, logged as inferred
      * both, or neither                          -> msbuild; a mixed directory
        still has to say -buildSystem cargo, and the discovery below names what
        is missing.

    An inferred cargo run goes through Assert-CargoParameters exactly like an
    explicit one, so no refusal can be bypassed by not naming the build system.
    #>
    $buildSystemOrigin = "specified"
    if (-not $buildSystemSpecified -and !$projectName) {
        $msbuildProjects = @(get-childitem "$projectPath\*" -Include "*.sln","*.proj","*.vcxproj","*.csproj" -ErrorAction SilentlyContinue)
        if ($msbuildProjects.Count -eq 0) {
            if ((Test-Path "$projectPath\Cargo.toml") -or (Test-Path "$projectPath\rust\Cargo.toml")) {
                $buildSystem = "cargo"
                $buildSystemOrigin = "inferred"
                log "no MSBuild project in $projectPath and a Cargo.toml is there: assuming -buildSystem cargo"
            }
        }
    }
    if ($buildSystem -eq 'cargo') {
        Assert-CargoParameters -Properties $callerProperties -Platforms $platforms `
            -Configurations $configurations -Target $target -CodeQl $codeql.IsPresent `
            -Dvl $dvl.IsPresent -Libclang $libclangPath
    }
    if (Test-Path -path $projectPath -PathType Container) {
        if (!$projectName) {
            <#
            C3: project identification. Cargo.toml joins the discovery list, and
            the file is chosen by -buildSystem rather than by directory order,
            because a directory can legitimately hold both a .vcxproj and a
            Cargo.toml (tests/buildtest-rust does). When -buildSystem was not
            given, only a directory with no MSBuild project at all is read as
            cargo (resolution above); a mixed directory stays msbuild, so the
            fixture still proves the choice is observed rather than guessed.
            #>
            if ($buildSystem -eq 'cargo') {
                if (!(Test-Path "$projectPath\Cargo.toml") -and (Test-Path "$projectPath\rust\Cargo.toml")) {
                    # rust/Cargo.toml is the default target when the root was
                    # given but points at the repository rather than the workspace.
                    $projectPath = "$projectPath\rust"
                }
                if (Test-Path "$projectPath\Cargo.toml") {
                    $projectName = "Cargo.toml"
                } else {
                    Write-Error "No Cargo.toml found in $projectPath."
                    exit 1
                }
            } else {
                # if not set, find the first msbuild target in projectPath
                $proj = @(get-childitem  $projectPath\* -Include "*.sln","*.proj","*.vcxproj","*.csproj")
                if ($proj.Count) {
                    $projectName = $proj[0].Name
                } else {
                    Write-Error "No msbuild projects found in $projectPath."
                }
            }
        }    
    }
    else {
        $projectName = split-path -leaf $projectPath
        $projectPath = Split-Path $projectPath
    }
    if (!(Test-Path "$projectPath\$projectName")) {
        Write-Error "Cannot find $projectName in '$projectPath'."
        exit 1
    }
    
    if (!$logdir) {
        if (-not [string]::IsNullOrEmpty($projectRootPath)) {
            $logdir = "$projectRootPath/logs"
        }
        else {
            $logdir = "./logs"
        }
    }

    if (!(test-path $logdir)) {
        $null = mkdir $logdir 
    }    
    if (!(test-path -PathType Container $logDir)) {
        Write-Error "$logDir must be a directory."
        exit 1
    }
    $logDir = Convert-path  $logDir
    log "Building $projectPath\$projectName with logging to: $logDir"
    if ($buildSystemOrigin -eq 'inferred') {
        log "build system: cargo (inferred: no MSBuild project in the directory; pass -buildSystem to choose explicitly)"
    } else {
        log "build system: $buildSystem"
    }

    if ("$($configurations[0])" -eq "all") {
        $configurations = @("Release", "Debug")
    } 

    if ("$($platforms[0])" -eq "all") {
        if ($buildSystem -eq 'cargo') {
            <#
            -platforms all means every architecture cargo-wdk targets: x64 and
            ARM64, x64 first so the platform CI builds is also the first to
            fail. ARM64 is a build-only gate (R20) - that is a reason not to
            test it, not a reason to build one architecture while reporting
            "all". Mark approved building ARM64 without a test run on
            2026-12-23 (t_c796236c review).
            #>
            $platforms = @("x64","ARM64")
        } else {
            $platforms = @()
            $match = Get-Content "$projectPath\$projectName" | Select-String -Pattern '|Win32' -SimpleMatch
            if ($match) {
                $platforms += "Win32"
            }
            $match = Get-Content "$projectPath\$projectName" | Select-String -Pattern '|x86' -SimpleMatch
            if ($match) {
                $platforms += "x86"
            }
            $match = Get-Content "$projectPath\$projectName" | Select-String -Pattern '|x64' -SimpleMatch
            if ($match) {
                $platforms += "x64"
            }
            $match = Get-Content "$projectPath\$projectName" | Select-String -Pattern '|ARM64' -SimpleMatch
            if ($match) {
                $platforms += "ARM64"
            }
        }
    }

    $consolelog = "/clp::NoSummary;"
    switch ($consoleLogLevel) {
        "Quiet" {
            $consolelog += "NoItemAndpropertiesList;ErrorsOnly;verbosity:quiet"
            $msVerbosity = "/verbosity:quiet"
        }
        "Normal" {        
            $consolelog += "NoItemAndpropertiesList;verbosity:normal"
            $msVerbosity = "/verbosity:normal"
        }
        "Verbose" {
            $consolelog += "verbosity:diagnostic"
            $msVerbosity = "/verbosity:diagnostic"
        }
    }
    if ($buildNumber -lt 0) {
        $buildNumber = buildNumber
        log "No build number specified, using $buildNumber"
    } else {
        log "Using specified build number: $buildNumber"
    }

    <#
    C7: version inputs come from the framework, once. The MSBuild path gets
    M.m.p from inc/version.props through htsCommon.props and inc/ntverp.h from
    the VersionFiles target. The cargo path has no MSBuild target to run, so
    this script runs the same versionfiles.ps1 - once, before any
    configuration is built - and exports STAMPINF_VERSION for stampinf. Nothing
    in rust/ re-derives the number, and there is no .ps1 in rust/ (§2.4).
    #>
    $stampinfVersion = ""
    $cargoStageRoot = $projectPath
    if ($buildSystem -eq 'cargo') {
        $incCandidates = @(Join-Path $projectPath 'inc')
        $parent = Split-Path $projectPath -Parent
        if (![string]::IsNullOrEmpty($parent)) {
            $incCandidates += (Join-Path $parent 'inc')
        }
        if (-not [string]::IsNullOrEmpty($projectRootPath)) {
            $incCandidates += (Join-Path $projectRootPath 'inc')
        }
        $incPath = $null
        foreach ($candidate in $incCandidates) {
            if ((Test-Path (Join-Path $candidate 'version.props')) -or (Test-Path (Join-Path $candidate 'ntverp.h'))) {
                $incPath = $candidate
                break
            }
        }
        if (-not $incPath) {
            $incPath = $incCandidates[0]
        }
        $version = readVersionProps -versionPropsFile (Join-Path $incPath 'version.props')
        if ($null -ne $version) {
            $versionArgs = $version
        } else {
            # htsCommon.props:29-37's defaults: the parameters carry them, so a
            # missing version.props keeps stamping 1.0.0 rather than failing.
            $versionArgs = @{ verMajor = "1"; verMinor = "0"; verRev = "0" }
        }
        log "version files: incPath $incPath version $($versionArgs.verMajor).$($versionArgs.verMinor).$($versionArgs.verRev) build number $buildNumber"
        & "$root\versionfiles.ps1" -incPath $incPath -BuildNumber $buildNumber `
            -verMajor $versionArgs.verMajor -verMinor $versionArgs.verMinor -verRev $versionArgs.verRev
        if ($buildNumber -ne 0) {
            # stampinf only stamps DriverVer when a version is given; cargo-wdk
            # passes no -v and stampinf reads this variable itself (§2.4).
            $stampinfVersion = "$($versionArgs.verMajor).$($versionArgs.verMinor).$($versionArgs.verRev).$buildNumber"
            log "STAMPINF_VERSION=$stampinfVersion"
        } else {
            log "build number 0: no STAMPINF_VERSION, cargo-wdk clock-stamps the INF"
        }
        if ([string]::IsNullOrEmpty($projectRootPath) -and (Split-Path $projectPath -Leaf) -eq 'rust') {
            # rust/ is the workspace; the repository root is where bin/ lives.
            $cargoStageRoot = $parent
        }
    }

    <#
        cargo-wdk: the build invokes `cargo wdk build`, so the wdk subcommand has to
        resolve. Two things answer it and they are not the same - cargo-wdk on PATH, or a
        project alias (tests/buildtest-rust aliases wdk onto `cargo run` so the C1-C9
        contract stays hermetic) - and getCargoWdkStatus reports which, because a PATH
        lookup would call the aliased fixture missing. When neither answers, the pinned
        cargo-wdk is installed once rather than stopping to print the command a reader has
        to type; -noCargoWdkInstall turns that into one named failure instead.
    #>
    if ($buildSystem -eq 'cargo') {
        $cargoWdk = getCargoWdkStatus -projectPath $projectPath
        <#
            What the probe actually read, for the failure messages only: "not found" without
            the listing that produced it is the kind of message that costs an hour.
        #>
        $probeSaid = ''
        if ($cargoWdk.probeError) { $probeSaid = " ($($cargoWdk.probeError))" }
        if ([string]::IsNullOrWhiteSpace($cargoWdk.probe)) {
            $probeSaid += " (cargo --list produced nothing to read)"
        }
        else {
            $probeSaid += " (cargo --list read: '" + (($cargoWdk.probe -replace '\s+', ' ').Trim()) + "')"
        }
        if ($cargoWdk.available) {
            $where = 'cargo-wdk on PATH'
            if ($cargoWdk.source -eq 'alias') { $where = "the project's alias ($($cargoWdk.line))" }
            log "cargo-wdk: 'cargo wdk' resolves from $where"
        }
        elseif ($noCargoWdkInstall) {
            exit-refused ("'cargo wdk' does not resolve in '$projectPath' and -noCargoWdkInstall was specified" +
                $probeSaid +
                ". Install it with 'cargo install cargo-wdk --version $cargoWdkVersion --locked', or drop -noCargoWdkInstall and the build will.")
        }
        else {
            $installCommand = "cargo install cargo-wdk --version $cargoWdkVersion --locked"
            log ("cargo-wdk: 'cargo wdk' does not resolve in $projectPath" + $probeSaid +
                "; installing the pinned cargo-wdk: $installCommand")
            & cargo install cargo-wdk --version $cargoWdkVersion --locked
            if ($LASTEXITCODE -ne 0) {
                exit-refused "installing cargo-wdk $cargoWdkVersion failed with exit code $LASTEXITCODE ($installCommand). Install it by hand, or pass -noCargoWdkInstall to report a missing cargo-wdk as one named error."
            }
            $cargoWdk = getCargoWdkStatus -projectPath $projectPath
            if (-not $cargoWdk.available) {
                exit-refused ("cargo-wdk was installed and 'cargo wdk' still does not resolve in '$projectPath'" +
                    $probeSaid +
                    ". Check that $env:CARGO_HOME\bin (or ~/.cargo/bin) is on PATH.")
            }
            log "cargo-wdk: installed $cargoWdkVersion; 'cargo wdk' resolves from cargo-wdk on PATH"
        }
    }

    <#
        The cargo path's toolchain hint. EWDK is the framework's default and an EWDK is not
        a cargo consumer - it supplies an MSBuild environment and no Visual Studio
        environment script - so the default is not a hint. A named toolset is: the cargo
        build resolves libclang, the SDK signing tools and the WDK content root from it,
        once per platform, and a failure names what could not be resolved.
    #>
    $cargoToolsetHint = $null
    if ($buildSystem -eq 'cargo' -and $toolset -ne 'EWDK') { $cargoToolsetHint = $toolset }
    $cargoToolchainResolved = @{}

    if ($codeql -and -not $PSBoundParameters.ContainsKey('target')) {
        <#
        The CodeQL extractor only observes compilation that happens while the
        database is created, so an incremental build can produce a database
        that is missing files, or that contains none at all when msbuild
        decides everything is already up to date. Rebuild, and this must
        happen before the msbuild argument line is assembled.
        #>
        $target = "Rebuild"
        log "no -target specified, using Rebuild so that codeql sees every compilation"
    }

    $msbuild = "msbuild.exe"
    #
    # use echoargs to test calling msbuild.
    # $msbuild = "EchoArgs.exe"
    #
    if ($wrapper) {
        $msbuild = "$($wrapper) $msbuild"
    }
    $msbuildArgs = @(
        "/t:$target",
        $msVerbosity,
        "/noLogo",
        "/nr:false",
        "/p:BuildNumber=$buildNumber"
    )
    if ($detailedSummary) {
        $msbuildArgs += "-detailedSummary"
    }
    if ($properties.count) {
        $props = $properties -join ';'
        $msbuildArgs += "/p:$($props)"
    }
    $projectFile = "$projectPath\$projectName"
    $err = 0
    $totalRunStart = Get-Date  
    $dashes = "====================="

    #
    # CodeQL setup. The analysis wraps the build rather than following it, so
    # the tooling is resolved once, before the build loop, and all of that lives
    # in buildFuncs.psm1. $codeQlBuild stays $null for a plain build, and nothing
    # below dereferences it unless it is set.
    #
    # not $codeQl: PowerShell variable names are case insensitive, so $codeQl and
    # the -codeql switch parameter above are the same variable, and a hashtable
    # cannot be assigned to a switch.
    #
    $codeQlBuild = $null
    if ($codeql) {
        $codeQlBuild = initializeCodeQl -codeqlHome $codeqlHome -codeqlCli $codeqlCli `
            -codeqlVersion $codeqlVersion -codeqlPacks $codeqlPacks `
            -codeqlDvlExe $codeqlDvlExe -jsonFile $codeqlJsonFile -htsToolsPath $htsToolsPath `
            -codeqlSuite $codeqlSuite `
            -codeqlOutputDir $codeqlOutputDir -codeqlDbDir $codeqlDbDir `
            -codeqlProjectFile $codeqlProjectFile -codeqlDriverName $codeqlDriverName `
            -logDir $logDir -projectPath $projectPath -projectName $projectName `
            -projectRootPath $projectRootPath -configurations $configurations `
            -dvl:$dvl -install:$installCodeQL
    }

    if (-not $noNugetRestore) {
        $packagesConfig = "$projectPath\packages.config"
        if (Test-Path $packagesConfig) {
            log "Restoring NuGet packages from $packagesConfig"
            nuget restore $packagesConfig -PackagesDirectory "$projectPath/packages" 
            if ($LASTEXITCODE -ne 0) {
                Write-Error "NuGet restore failed with exit code $LASTEXITCODE."
                exit $LASTEXITCODE
            }
        }
    }

    foreach ($config in $configurations) {
        foreach ($platform in $platforms) {
            $logPrefix = "$($target.replace(':','-'))_${config}_$($platform.replace(' ','-'))"
            $log = "$logDir\${logPrefix}.log"
            $errlog = "$logDir\${logPrefix}_errors.log"
            $warnlog = "$logDir\${logPrefix}_warnings.log"
            $codeQlPaths = @{}
            $codeQlArgs = @{}
            if ($null -ne $codeQlBuild) {
                $codeQlPaths = getCodeQlPaths -codeQl $codeQlBuild -config $config -platform $platform
                $codeQlArgs = @{
                    codeQlCmd = $codeQlBuild.cli
                    codeQlDb = $codeQlPaths.database
                    codeQlSuite = $codeQlBuild.suite
                    codeQlSarif = $codeQlPaths.sarif
                    codeQlLog = $codeQlPaths.log
                    sourceRoot = $codeQlBuild.sourceRoot
                    codeQlJobs = $codeqlJobs
                }
            }
            $doBuildArgs = @{
                toolSet = $toolset 
                consoleLog = $consolelog
                config = $config 
                platform = $platform
                msBuild = $msBuild 
                projectFile = $projectFile
                cmdCommon = $msbuildArgs
                log = $log 
                errlog = $errlog 
                warnlog = $warnlog
                projectPath = $projectPath
                buildMod = $buildModule
            } + $codeQlArgs

            $runStart = Get-Date
            log " $dashes Starting $config $platform $target $dashes`n"
            if ($null -ne $codeQlBuild) {
                # the codeql narration is in its own log, so point at it: this is
                # where the live progress of the next ten minutes is.
                log " codeql analysis progress: $($codeQlPaths.log)"
            }
            <#
            The dispatch. Everything above this point - project resolution,
            -logDir handling, the -buildNumber resolution, the version files,
            the per-run log paths, the exit-code and warning inspection below -
            is shared by both build systems rather than duplicated (§2.5.3).
            #>
            <#
                C2, and issue #15. When the caller named a toolset, the cargo build
                resolves the three inputs cargo does not supply from it - libclang, the SDK
                signing tools and the WDK content root - once per platform, because the
                platform decides which nuget WDK package is preferred. Without a hint the
                environment is used exactly as inherited, which is what CI and the hermetic
                contract test rely on.
            #>
            if ($buildSystem -eq 'cargo' -and $cargoToolsetHint) {
                if (-not $cargoToolchainResolved.ContainsKey($platform)) {
                    $cargoEnvArgs = @{
                        toolset      = $cargoToolsetHint
                        projectPath  = $projectPath
                        architecture = $(if ($platform -eq 'ARM64') { 'arm64' } else { 'x64' })
                    }
                    # an explicit -libclangPath wins inside cargoEnv, which validates it
                    if ($libclangPath) { $cargoEnvArgs['libclangPath'] = $libclangPath }
                    & "$root\cargoEnv.ps1" @cargoEnvArgs
                    if ($LASTEXITCODE -ne 0) {
                        Write-Output "ERROR: the cargo toolchain environment could not be resolved from -toolset $cargoToolsetHint for $platform. cargoEnv.ps1 named what it could not find; see docs/cargoEnv.md."
                        exit 1
                    }
                    $cargoToolchainResolved[$platform] = $true
                }
            }
            if ($buildSystem -eq 'cargo') {
                $larr = @(doCargoBuild -config $config -platform $platform -target $target `
                        -projectPath $projectPath -log $log -errlog $errlog -warnlog $warnlog `
                        -stampinfVersion $stampinfVersion -cargoArgs $buildArgs -stageRoot $cargoStageRoot `
                        -libclangPath $libclangPath)
            } else {
                $larr = @(doBuild @doBuildArgs)
            }
            $runEnd = Get-Date
            if ($larr.Count -eq 0)
            {
                $err = 1
            }
            else
            {
                $err = $larr[-1] # The last line is the $LASTEXITCODE
                if ($larr.Count -gt 1)
                { 
                    Write-Output $larr[0..$($larr.Count - 2)] # drop last line
                }
            }
            if (Test-Path $errlog) {
                if((Get-Item $errlog).length -gt 0){
                    Write-Output " There were errors in the $config $platform $target"
                    Write-Output " Errors:"
                    get-content $errlog | Write-Output
                    $err = 1
                } else {
                    Remove-item $errlog
                }
            }
            if (Test-Path $warnlog) {
                if((Get-Item $warnlog).length -gt 0){
                    $badWarnings = @(filterWarnings -warningFile $warnlog -projectPath $projectPath -projectRoot $projectRootPath)
                    if ($badWarnings.Count) {
                        Write-Output " There were unexpected warnings in the $config $platform $target Build."
                        Write-Output " Warnings:"
                        $badWarnings | Write-Output
                        $err = 1
                    }
                } else {
                    Remove-item $warnlog
                }
            }        
            if ($null -ne $codeQlBuild) {
                $findings = publishCodeQlAnalysis -codeQl $codeQlBuild -paths $codeQlPaths `
                    -config $config -platform $platform -dvl:$dvl -failOnResults:$codeqlFailOnResults
                if ($findings -lt 0 -or ($findings -gt 0 -and $codeqlFailOnResults)) {
                    # -1 is an analysis that produced no sarif at all
                    $err = 1
                }
            }
            log $(" $dashes $config $platform $target Complete Status $err Time {0:g} $dashes`n" -f   $($runEnd - $runStart))
            if ($err -ne 0) {
                Write-Output " There were errors in the $config $platform $target. Error: $err."
                exit $err
            }
        }
    }
    $totalRunEnd = Get-Date
    Write-Output (" Total Build Time {0:g} " -f $($totalRunEnd - $totalRunStart))
    exit $err

}
catch {
    Write-Output $_ | Format-List * -Force | Out-String
    exit 1
}
finally {
    get-module -name buildFuncs | Remove-Module 
}

