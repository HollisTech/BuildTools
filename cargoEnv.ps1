<#

.SYNOPSIS
    Resolves the toolchain environment the cargo (Rust) build path needs.

.DESCRIPTION
    A cargo build starts from no Visual Studio environment at all (contract element C2),
    but three of its inputs live in one: libclang.dll, because wdk-sys and htsvsp-abi run
    bindgen and bindgen aborts without it; certmgr.exe/signtool.exe, because cargo-wdk signs
    the package it produces; and the WDK content root, because wdk-build reads the headers
    and libraries a driver compiles against from there.

    None of the three is assumed to be at a particular path. The caller names a toolset -
    the same command-line hint build.ps1 uses for the cargo path - and this script evaluates
    that toolset's own environment script. Every directory it then searches is one the
    toolchain reports about itself: VCToolsInstallDir, WindowsSdkDir/WindowsSDKVersion,
    and PATH as the environment script leaves it. Anything that has to be found by
    searching is reported as such, with the directories that were tried, so a failure
    says what was looked for and where rather than only that nothing was found.

    The WDK content root is the exception to "the toolset reports it", because a WDK can
    arrive in a project instead of on the machine: Microsoft.Windows.WDK.<arch>.<version>
    restored from nuget, whose c\ folder mirrors a WDK root. That is BuildTools issue #15 -
    a nuget WDK is per-project and version-specific, so a package that is present but whose
    Include/Lib trees do not resolve is an ERROR naming the package, never a silent
    fallback to the machine's installed WDK (which would build against another servicing).
    See getWdkContentRoot in buildFuncs.psm1 for the rules and their order.

    This script changes no build behaviour: it resolves, validates and reports. The cargo
    build then takes the result through LIBCLANG_PATH, PATH and WDKContentRoot.

.PARAMETER toolset
    The toolchain hint - where the MSVC and SDK toolchain is. One of "EWDK", "VS2026",
    "VS2022", "VS2019", "VS2017", "VS2015", the set build.ps1 documents. Default
    "VS2026", because the cargo path is not an EWDK consumer (an EWDK supplies an
    MSBuild environment and no Visual Studio environment script) and VS2026 is the
    toolset the driver repository's workflows pin.

.PARAMETER libclangPath
    A directory holding libclang.dll, or the dll itself. Validated, and used in
    preference to any resolution.

.PARAMETER sdkToolsPath
    A directory holding certmgr.exe and signtool.exe. Validated, and used in preference
    to any resolution.

.PARAMETER wdkContentRoot
    A WDK content root: the folder holding Include\<version>\km and Lib\<version>. Validated,
    and used in preference to any resolution. The WDKContentRoot environment variable is
    honoured the same way, so an environment that already named a root is not re-guessed.

.PARAMETER projectPath
    The project directory, whose restored WDK nuget packages are candidates for the content
    root: <projectPath>\packages\Microsoft.Windows.WDK.<arch>.<version>\c, then
    <projectPath>\..\packages\..., then <projectPath> itself. Defaults to this directory.

.PARAMETER architecture
    x64 or arm64: which nuget WDK package to prefer when a project has several. Default x64.

.PARAMETER githubEnv
    Writes the resolved values where later CI steps can see them: LIBCLANG_PATH and
    WDKContentRoot into $env:GITHUB_ENV, the signing tools directory into $env:GITHUB_PATH.
    Requires GitHub Actions' own environment files to be present, and fails by name when
    they are not, because a silently unwritten variable would be a green step with no effect.

.EXAMPLE
    .\cargoEnv.ps1 -toolset VS2026
    Reports which toolchain the hint resolves to, the libclang directory, the SDK tools
    directory and the WDK content root, and exports them in the session.

.EXAMPLE
    .\cargoEnv.ps1 -toolset VS2026 -githubEnv
    The CI form of the same resolution, written to GITHUB_ENV/GITHUB_PATH for the
    build, test and lint steps that follow.

.NOTES
    Same toolset set as build.ps1 and wdkEnv.ps1. See docs/cargoEnv.md.

#>
param(
    [ValidateSet("EWDK","VS2026","VS2022","VS2019","VS2017","VS2015")]
    [string]$toolset="VS2026",
    [string]$libclangPath=$null,
    [string]$sdkToolsPath=$null,
    [string]$wdkContentRoot=$null,
    [string]$projectPath=".",
    [ValidateSet("x64","arm64")]
    [string]$architecture="x64",
    [switch]$githubEnv
)

Set-StrictMode -Version 3
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'buildFuncs.psm1') -Force

<#
    Every rule that runs is recorded here, so the failure message can say which ones were
    tried and a success can say which one answered. "Found it" is only useful next to
    "this is why it is there".
#>
$script:tried = New-Object 'System.Collections.Generic.List[string]'

<#
    Environment lookups go through .NET rather than $env:, so a variable the toolchain
    did not set reads as empty instead of tripping Set-StrictMode.
#>
function env-or-empty {
    param([Parameter(Mandatory = $true)][string]$Name)
    $value = [Environment]::GetEnvironmentVariable($Name)
    if ($null -eq $value) { return '' }
    return $value
}

<#
    A libclang answer is a directory holding libclang.dll. The parameter and the
    environment variable both accept the dll itself, so both shapes are accepted here and
    normalised to the directory bindgen wants.
#>
function resolve-libclang-dir {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    if (Test-Path -Path $Path -PathType Leaf) {
        $Path = Split-Path -Path $Path -Parent
    }
    if (-not (Test-Path -Path $Path -PathType Container)) { return $null }
    if (-not (Test-Path -Path (Join-Path $Path 'libclang.dll') -PathType Leaf)) { return $null }
    return (Resolve-Path -Path $Path).Path
}

<#
    Let the toolset state its own environment. This is the whole point of the -toolset
    hint: the script below does not know where Visual Studio is installed, which year it
    is, or which SDK servicing it paired with - the hint answers that, and vsdevcmd.bat
    answers with the directories.
#>
Write-Host "cargoEnv: toolset hint '$toolset'"
$cmdScripts = @(getVsCmdScripts -ToolsVersion $toolset)
foreach ($cmdScript in $cmdScripts) {
    <#
        vsdevcmd.bat takes the architecture. Ask for the build's own - host x64, target
        x64 - so the SDK bin directory it puts on PATH is the x64 one cargo-wdk signs
        from. Other toolsets' scripts (an EWDK's SetupBuildEnv.cmd) take no such
        arguments, so nothing is passed to them.
    #>
    if ((Split-Path -Path $cmdScript -Leaf) -ieq 'vsdevcmd.bat') {
        Invoke-CmdScript -command $cmdScript -ArgumentList '-arch=amd64 -host_arch=amd64 -no_logo'
    }
    else {
        Invoke-CmdScript -command $cmdScript
    }
    Write-Host "cargoEnv: evaluated $cmdScript"
}
Write-Host ("cargoEnv: VSCMD_VER=" + (env-or-empty 'VSCMD_VER') +
    " VCToolsInstallDir=" + (env-or-empty 'VCToolsInstallDir') +
    " WindowsSdkDir=" + (env-or-empty 'WindowsSdkDir') +
    " WindowsSDKVersion=" + (env-or-empty 'WindowsSDKVersion'))

$libclang = $null
$libclangRule = $null

<#
    Rule 1: what the caller said. An explicit answer wins and is validated here, so a
    wrong path fails with a message naming the parameter rather than as a bindgen panic.
#>
if (-not [string]::IsNullOrWhiteSpace($libclangPath)) {
    $script:tried.Add("-libclangPath '$libclangPath'")
    $libclang = resolve-libclang-dir -Path $libclangPath
    if (-not $libclang) {
        Write-Host "ERROR: -libclangPath '$libclangPath' does not hold libclang.dll. Point it at the directory holding libclang.dll, or at the dll. bindgen aborts without it."
        exit 1
    }
    $libclangRule = '-libclangPath'
}

<#
    Rule 2: what the environment already said. C2 leaves LIBCLANG_PATH exactly as the
    caller set it, so an environment that worked before is not overridden by a guess.
#>
if (-not $libclang) {
    $fromEnv = env-or-empty 'LIBCLANG_PATH'
    if (-not [string]::IsNullOrWhiteSpace($fromEnv)) {
        $script:tried.Add("LIBCLANG_PATH '$fromEnv'")
        $libclang = resolve-libclang-dir -Path $fromEnv
        if ($libclang) { $libclangRule = 'LIBCLANG_PATH' }
    }
}

<#
    Rule 3: the toolset's own LLVM component. When it is installed it ships inside the
    toolset that owns it, and the toolset has just named its root - so this is a lookup
    under a directory the toolchain reported, not an assumption about where Visual
    Studio lives.
#>
if (-not $libclang) {
    $vcTools = env-or-empty 'VCToolsInstallDir'
    if (-not [string]::IsNullOrWhiteSpace($vcTools)) {
        $candidate = Join-Path -Path (Join-Path -Path (Join-Path -Path $vcTools 'Llvm') 'x64') 'bin'
        $script:tried.Add("'$candidate' (the LLVM component under VCToolsInstallDir)")
        $libclang = resolve-libclang-dir -Path $candidate
        if ($libclang) { $libclangRule = 'VCToolsInstallDir\Llvm\x64\bin' }
    }
}

<#
    Rule 4: PATH, as the toolset environment left it. A standalone LLVM installer and the
    LLVM component both add themselves here; searching what PATH says is different from
    asserting that a particular directory exists.
#>
if (-not $libclang) {
    $script:tried.Add('every directory on the resolved PATH')
    $pathValue = env-or-empty 'PATH'
    if (-not [string]::IsNullOrWhiteSpace($pathValue)) {
        foreach ($dir in ($pathValue -split ';')) {
            if ([string]::IsNullOrWhiteSpace($dir)) { continue }
            $libclang = resolve-libclang-dir -Path $dir
            if ($libclang) {
                $libclangRule = "PATH entry '$dir'"
                break
            }
        }
    }
}

<#
    Rule 5: a bounded search of the standard program roots, reported rather than assumed.
    Nothing is expected to be at any particular path - the search reports what it finds -
    and the depth is capped so this stays a probe rather than a filesystem crawl. It runs
    only when the four cheaper rules found nothing.
#>
if (-not $libclang) {
    foreach ($rootName in @('ProgramFiles','ProgramFiles(x86)')) {
        $root = env-or-empty $rootName
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        if (-not (Test-Path -Path $root -PathType Container)) { continue }
        $script:tried.Add("a search of '$root' to depth 3")
        $found = Get-ChildItem -Path $root -Filter 'libclang.dll' -File -Recurse -Depth 3 -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($found) {
            $libclang = $found.DirectoryName
            $libclangRule = "search of '$root'"
            break
        }
    }
}

if (-not $libclang) {
    Write-Host "ERROR: libclang.dll was not found, and bindgen (wdk-sys, htsvsp-abi) aborts without it. Tried: $(($script:tried) -join '; ')."
    Write-Host "Install the LLVM component in the $toolset toolset, install LLVM, or pass -libclangPath (or set LIBCLANG_PATH) to the directory holding libclang.dll."
    exit 1
}

$sdkTools = $null
$sdkToolsRule = $null

<#
    The signing tools follow the same order: explicit, then the SDK servicing the toolset
    paired with, then PATH.
#>
if (-not [string]::IsNullOrWhiteSpace($sdkToolsPath)) {
    $script:tried.Add("-sdkToolsPath '$sdkToolsPath'")
    if ((Test-Path -Path (Join-Path $sdkToolsPath 'certmgr.exe')) -and
        (Test-Path -Path (Join-Path $sdkToolsPath 'signtool.exe'))) {
        $sdkTools = (Resolve-Path -Path $sdkToolsPath).Path
        $sdkToolsRule = '-sdkToolsPath'
    }
    else {
        Write-Host "ERROR: -sdkToolsPath '$sdkToolsPath' does not hold both certmgr.exe and signtool.exe. cargo-wdk signs the package with both."
        exit 1
    }
}

if (-not $sdkTools) {
    $sdkDir = env-or-empty 'WindowsSdkDir'
    $sdkVersion = env-or-empty 'WindowsSDKVersion'
    if (-not [string]::IsNullOrWhiteSpace($sdkDir) -and -not [string]::IsNullOrWhiteSpace($sdkVersion)) {
        # Both values end in a separator as vsdevcmd leaves them.
        $candidate = Join-Path -Path (Join-Path -Path (Join-Path -Path $sdkDir 'bin') $sdkVersion.TrimEnd('\')) 'x64'
        $script:tried.Add("'$candidate' (the SDK the toolset selected)")
        if ((Test-Path -Path (Join-Path $candidate 'certmgr.exe')) -and
            (Test-Path -Path (Join-Path $candidate 'signtool.exe'))) {
            $sdkTools = (Resolve-Path -Path $candidate).Path
            $sdkToolsRule = 'WindowsSdkDir/WindowsSDKVersion'
        }
    }
}

if (-not $sdkTools) {
    $script:tried.Add('every directory on the resolved PATH')
    $pathValue = env-or-empty 'PATH'
    if (-not [string]::IsNullOrWhiteSpace($pathValue)) {
        foreach ($dir in ($pathValue -split ';')) {
            if ([string]::IsNullOrWhiteSpace($dir)) { continue }
            if (-not (Test-Path -Path $dir -PathType Container)) { continue }
            if ((Test-Path -Path (Join-Path $dir 'certmgr.exe')) -and
                (Test-Path -Path (Join-Path $dir 'signtool.exe'))) {
                $sdkTools = (Resolve-Path -Path $dir).Path
                $sdkToolsRule = "PATH entry '$dir'"
                break
            }
        }
    }
}

if (-not $sdkTools) {
    Write-Host "ERROR: no directory holding both certmgr.exe and signtool.exe was found, and cargo-wdk signs the package with both. Tried: $(($script:tried) -join '; ')."
    Write-Host "Install the Windows SDK tools for the $toolset toolset, or pass -sdkToolsPath to the x64 tools directory."
    exit 1
}

<#
    The WDK content root, by the rules getWdkContentRoot documents - and the one place
    issue #15 lands. A nuget WDK restored into the project is a candidate, and a package
    that is present but does not resolve stops the script by name instead of letting the
    machine's installed WDK answer in its place: the driver would then be built against a
    different servicing than the one it was packaged with.

    The KitsRoot10 value is read here rather than inside the resolver so the resolver stays
    a pure decision over paths, which is what its tests exercise.
#>
$kitsRoot10 = $null
try {
    $kits = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -Name 'KitsRoot10' -ErrorAction Stop
    if ($kits -and $kits.PSObject.Properties.Name -contains 'KitsRoot10') { $kitsRoot10 = $kits.KitsRoot10 }
}
catch {
    # no registry value is a normal state on a machine whose WDK came from nuget or an eWDK
    $kitsRoot10 = $null
}

$wdkSearchRoots = @()
foreach ($candidate in @($projectPath, (Split-Path -Path $projectPath -Parent))) {
    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
    if (Test-Path -LiteralPath $candidate -PathType Container) {
        $wdkSearchRoots += (Resolve-Path -LiteralPath $candidate).Path
    }
}

$wdk = getWdkContentRoot -explicitRoot $wdkContentRoot `
    -envRoot (env-or-empty 'WDKContentRoot') `
    -searchRoots $wdkSearchRoots `
    -toolsetRoot (env-or-empty 'WindowsSdkDir') `
    -registryRoot $kitsRoot10 `
    -architecture $architecture

if (-not $wdk.root) {
    Write-Host "ERROR: $($wdk.error)"
    Write-Host "Note issue #15: a nuget-based WDK is per-project and version-specific, so its paths are validated here rather than assumed (docs/cargoEnv.md)."
    exit 1
}

Write-Host "cargoEnv: libclang   $libclang  (resolved by: $libclangRule)"
Write-Host "cargoEnv: sdk tools  $sdkTools  (resolved by: $sdkToolsRule)"
Write-Host "cargoEnv: wdk root   $($wdk.root)  (resolved by: $($wdk.rule))"

<#
    Export in this session too, so a local caller can build in it after running this - and
    so a build.ps1 that invoked this script hands the same three answers to the cargo
    process it starts.
#>
$env:LIBCLANG_PATH = $libclang
$env:WDKContentRoot = $wdk.root
<#
    The signing tools go on PATH because that is how cargo-wdk finds signtool.exe and
    certmgr.exe; the directory is prepended, not appended, so the toolset's own SDK wins
    over an older one already on PATH. Guarded so running this twice does not stack.
#>
$pathEntries = @((env-or-empty 'PATH') -split ';' | Where-Object { $_ })
if ($pathEntries -notcontains $sdkTools) {
    $env:PATH = (@($sdkTools) + $pathEntries) -join ';'
    Write-Host "cargoEnv: prepended the signing tools directory to PATH"
}

if ($githubEnv) {
    $githubEnvFile = env-or-empty 'GITHUB_ENV'
    $githubPathFile = env-or-empty 'GITHUB_PATH'
    if ([string]::IsNullOrWhiteSpace($githubEnvFile) -or [string]::IsNullOrWhiteSpace($githubPathFile)) {
        Write-Host "ERROR: -githubEnv needs GITHUB_ENV and GITHUB_PATH, and this session has neither. Run outside CI without -githubEnv."
        exit 1
    }
    "LIBCLANG_PATH=$libclang" | Out-File -FilePath $githubEnvFile -Append -Encoding utf8
    "WDKContentRoot=$($wdk.root)" | Out-File -FilePath $githubEnvFile -Append -Encoding utf8
    $sdkTools | Out-File -FilePath $githubPathFile -Append -Encoding utf8
    Write-Host "cargoEnv: exported LIBCLANG_PATH and WDKContentRoot to GITHUB_ENV and the signing tools directory to GITHUB_PATH"
}

exit 0
