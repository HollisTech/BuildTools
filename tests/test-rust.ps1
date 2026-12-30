<#
.SYNOPSIS
    Assert build.ps1's cargo path against the C1-C9 contract.

.DESCRIPTION
    PLAN.md §2.5.1 defines "supports Rust builds" as nine checkable elements. This
    script asserts one row per element, each row failing when only that element
    breaks, against tests/buildtest-rust - a plain crate with no WDK, no bindgen and
    no cargo-wdk dependency, which impersonates `cargo wdk` through a cargo alias so
    that the whole contract is testable in CI on a runner with nothing installed but
    the Rust toolchain.

    What this fixture cannot cover: a real UMDF package built, packaged, infverif'd,
    signed and installed. That half of the contract is the consuming project's gate
    (PLAN.md M0b), which is why docs/internal/cargo-contract.md says so.

    The results are printed as one line per row and written to
    cargo-contract-results.json next to this script; the process exits non-zero if
    any row failed, which is what tests/test1.ps1 (and so BuildTools' CI) checks.
#>
param(
    [string] $fixturePath = $null
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$buildScript = Join-Path (Split-Path $root -Parent) 'build.ps1'
if ([string]::IsNullOrEmpty($fixturePath)) {
    $fixturePath = Join-Path $root 'buildtest-rust'
}
$fixturePath = Convert-Path $fixturePath
$logs = Join-Path $fixturePath 'logs'
$argvRecord = Join-Path $fixturePath 'argv-record.txt'
$stampinfRecord = Join-Path $fixturePath 'stampinf-record.txt'
$ntverp = Join-Path $fixturePath 'inc\ntverp.h'
$allowedWarnings = Join-Path $fixturePath 'allowed-warnings.json'
$resultsFile = Join-Path $root 'cargo-contract-results.json'
$rows = @()
$script:status = $true

function Write-Row {
    param(
        [string] $Element,
        [string] $What,
        [bool] $Passed,
        [string] $Detail = "")
    $script:rows += [pscustomobject]@{
        element = $Element
        assertion = $What
        passed = $Passed
        detail = $Detail
    }
    if ($Passed) {
        Write-Output ("  PASS [$Element] $What")
    } else {
        $script:status = $false
        Write-Output ("  FAIL [$Element] $What" + $(if ($Detail) { " -- $Detail" } else { "" }))
    }
}

<#
    Run build.ps1 against the fixture and return what the caller can assert on: the
    exit code, the console output (which is where the resolved project path is
    logged), and the argument vector the build tool was actually handed.
#>
function Invoke-FixtureBuild {
    param(
        [hashtable] $Extra = @{},
        # how -buildSystem is passed: "cargo"/"msbuild" state it explicitly,
        # "default" omits it so the directory decides (C3's inference rows).
        [ValidateSet("cargo","msbuild","default")]
        [string] $Mode = "cargo",
        [string] $ProjectPath = $fixturePath
    )
    $localLogs = Join-Path $ProjectPath 'logs'
    $localArgv = Join-Path $ProjectPath 'argv-record.txt'
    if (Test-Path $localArgv) { Remove-Item $localArgv -Force }
    $parameters = @{
        projectPath = $ProjectPath
        logDir = $localLogs
        buildNumber = 7
    }
    if ($Mode -ne "default") {
        $parameters["buildSystem"] = $Mode
        $parameters["configurations"] = "Release"
        $parameters["platforms"] = "x64"
    }
    foreach ($key in $Extra.Keys) { $parameters[$key] = $Extra[$key] }
    Write-Output ("---- build.ps1 " + (($parameters.GetEnumerator() | Sort-Object Name | ForEach-Object { "-$($_.Key) '$($_.Value)'" }) -join " "))
    $output = & $buildScript @parameters *>&1 | Out-String
    $code = $LASTEXITCODE
    $argv = ""
    if (Test-Path $localArgv) { $argv = (Get-Content $localArgv -Raw) }
    [pscustomobject]@{
        Output = $output
        Code = $code
        Argv = $argv
    }
}

# fresh state, so nothing below can be a leftover reading as a pass
foreach ($stale in @($logs, (Join-Path $fixturePath 'bin'), (Join-Path $fixturePath 'target'), $ntverp, $stampinfRecord, $argvRecord)) {
    if (Test-Path $stale) { Remove-Item $stale -Recurse -Force }
}

Write-Output "== C1: one vocabulary =="
$run = Invoke-FixtureBuild
Write-Row "C1" "-configurations Release -> --profile release, -platforms x64 -> --target-arch amd64" `
    ($run.Code -eq 0 -and $run.Argv -match 'wdk build --target-arch amd64 --profile release') `
    ("exit $($run.Code); argv '$($run.Argv.Trim())'")

$run = Invoke-FixtureBuild -Extra @{ configurations = "Debug"; platforms = "ARM64" }
Write-Row "C1" "-configurations Debug -> --profile dev, -platforms ARM64 -> --target-arch arm64" `
    ($run.Code -eq 0 -and $run.Argv -match 'wdk build --target-arch arm64 --profile dev') `
    ("exit $($run.Code); argv '$($run.Argv.Trim())'")

$run = Invoke-FixtureBuild -Extra @{ platforms = "all" }
$allLines = @($run.Argv -split "`r?`n" | Where-Object { $_ })
Write-Row "C1" "-platforms all -> one build per cargo-wdk target, amd64 then arm64" `
    ($run.Code -eq 0 -and $allLines.Count -eq 2 -and `
        ($allLines[0] -match 'wdk build --target-arch amd64') -and `
        ($allLines[1] -match 'wdk build --target-arch arm64')) `
    ("exit $($run.Code); argv '$($run.Argv.Trim())'")

$run = Invoke-FixtureBuild -Extra @{ target = "Rebuild" }
Write-Row "C1" "-target Rebuild -> cargo wdk clean then cargo wdk build" `
    ($run.Code -eq 0 -and $run.Argv -match 'wdk clean' -and $run.Argv -match 'wdk build' -and `
        ($run.Argv.IndexOf("wdk clean") -lt $run.Argv.IndexOf("wdk build"))) `
    ("exit $($run.Code); argv '$($run.Argv.Trim())'")

$run = Invoke-FixtureBuild -Extra @{ target = "Clean" }
Write-Row "C1" "-target Clean -> cargo wdk clean only" `
    ($run.Code -eq 0 -and $run.Argv -match 'wdk clean' -and $run.Argv -notmatch 'wdk build') `
    ("exit $($run.Code); argv '$($run.Argv.Trim())'")

foreach ($refusal in @(
        @{ name = "-platforms x86"; extra = @{ platforms = "x86" }; expect = "-platforms x86" },
        @{ name = "-properties a=b"; extra = @{ properties = @("a=b") }; expect = "-properties" })) {
    $run = Invoke-FixtureBuild -Extra $refusal.extra
    Write-Row "C1" "$($refusal.name) is refused by name, without invoking cargo" `
        ($run.Code -ne 0 -and $run.Argv -eq "" -and $run.Output -match [regex]::Escape($refusal.expect)) `
        ("exit $($run.Code); cargo invoked: $($run.Argv -ne ''); output matched: $($run.Output -match [regex]::Escape($refusal.expect))")
}

<#
    -toolset is the cargo path's toolchain hint, not an MSBuild concept to refuse: it
    locates libclang, the SDK signing tools and the WDK content root (C2) and selects no
    compiler. What this asserts is the contract change itself - the hint is handed to the
    resolution and the parameter is not refused - and not that the resolution succeeds:
    whether a given toolset is installed on the machine running this test is not the
    contract, and asserting it would make the row machine-dependent.
#>
$run = Invoke-FixtureBuild -Extra @{ toolset = "VS2022" }
Write-Row "C1" "-toolset VS2022 is accepted as the toolchain hint (handed to the resolution, not refused)" `
    (($run.Output -match "toolset hint 'VS2022'") -and ($run.Output -notmatch 'is an MSBuild concept')) `
    ("the resolution did not receive the hint, or the parameter was refused as an MSBuild concept")

Write-Output "== C2: environment is resolved, not assumed =="
$run = Invoke-FixtureBuild -Extra @{ libclangPath = "C:\does\not\exist\libclang.dll" }
Write-Row "C2" "-libclangPath that does not exist fails up front, naming the parameter, before cargo runs" `
    ($run.Code -ne 0 -and $run.Argv -eq "" -and $run.Output -match '\-libclangPath') `
    ("exit $($run.Code); cargo invoked: $($run.Argv -ne '')")

<#
    Without -toolset nothing is resolved: the environment is used exactly as inherited.
    That is what keeps this whole file hermetic on a runner with nothing installed, and it
    is a rule rather than an accident, so it is asserted here.
#>
$run = Invoke-FixtureBuild
Write-Row "C2" "no -toolset means no toolchain resolution: the environment is used as inherited" `
    (($run.Output -notmatch 'cargoEnv: toolset hint') -and ($run.Output -match 'cargo-wdk:')) `
    "the run resolved a toolchain without being given a hint, or did not report the cargo-wdk rule"

Write-Output "== C2: cargo-wdk is located, not assumed =="
$run = Invoke-FixtureBuild
<#
    Which of the two answered - the alias or cargo-wdk on PATH - depends on the machine
    (a developer box has cargo-wdk installed and the fixture's alias wins at runtime; a
    bare runner has only the alias), so this row asserts the rule was reported and the
    build ran, not which rule it was. The parse itself is pinned by the two rows below.
#>
Write-Row "C2" "'cargo wdk' is reported as resolved, from a named rule, and the build runs" `
    ($run.Code -eq 0 -and $run.Argv -match 'wdk build' -and
        $run.Output -match "cargo-wdk: 'cargo wdk' resolves from") `
    ("exit $($run.Code); rule not reported; output: " + (($run.Output -split "`r?`n" | Where-Object { $_ -match 'cargo-wdk' }) -join ' | '))

<#
    build.ps1 removes buildFuncs from the session in its own finally block, so the module is
    imported here - after the last build.ps1 call above and before the pure-function rows
    below, which must not be separated from the import by another build.
#>
Import-Module (Join-Path (Split-Path $root -Parent) 'buildFuncs.psm1') -Force

$absent = getCargoWdkStatus -listOutput @('Installed Commands:', '    add                  Add dependencies', '    wdk-none             not it', '    wdk                  alias: run --quiet --')
Write-Row "C2" "getCargoWdkStatus reads an aliased wdk as available, from the alias (not a PATH lookup)" `
    ($absent.available -and $absent.source -eq 'alias') `
    "available=$($absent.available) source=$($absent.source)"

$none = getCargoWdkStatus -listOutput @('Installed Commands:', '    add                  Add dependencies', '    build                Compile a local package')
Write-Row "C2" "getCargoWdkStatus reads a list without wdk as absent, which is what triggers the pinned install" `
    ((-not $none.available) -and $none.source -eq 'absent') `
    "available=$($none.available) source=$($none.source)"

$external = getCargoWdkStatus -listOutput @('Installed Commands:', '    add                  Add dependencies', '    wdk')
Write-Row "C2" "getCargoWdkStatus reads an installed cargo-wdk (a bare command column) as available" `
    ($external.available -and $external.source -eq 'subcommand') `
    "available=$($external.available) source=$($external.source)"

Write-Output "== C2: the WDK content root is validated, not assumed (issue #15) =="
$wdkRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("wdk-fixture-" + [System.Guid]::NewGuid().ToString("N"))
$brokenProject = Join-Path $wdkRoot 'broken'
$goodProject = Join-Path $wdkRoot 'good'
try {
    <#
        A package that mirrors what a stale or partial nuget restore leaves: an Include
        tree with no km/um headers - the shape a Windows SDK also has - so "the directory
        exists" is true and "the paths resolve" is false.
    #>
    $brokenC = Join-Path $brokenProject 'packages\Microsoft.Windows.WDK.x64.10.0.26100.1\c'
    $null = New-Item -ItemType Directory -Path (Join-Path $brokenC 'Include\10.0.26100.0\shared') -Force
    $null = New-Item -ItemType Directory -Path (Join-Path $brokenC 'Lib\10.0.26100.0') -Force

    $goodC = Join-Path $goodProject 'packages\Microsoft.Windows.WDK.x64.10.0.28000.2526\c'
    $null = New-Item -ItemType Directory -Path (Join-Path $goodC 'Include\10.0.28000.0\km') -Force
    $null = New-Item -ItemType Directory -Path (Join-Path $goodC 'Lib\10.0.28000.0') -Force

    $broken = getWdkContentRoot -searchRoots @($brokenProject) -architecture x64
    Write-Row "C2" "a nuget WDK whose Include/Lib do not resolve fails by name, and does not fall back to the machine's WDK" `
        ((-not $broken.root) -and $broken.error -match 'Microsoft.Windows.WDK.x64.10.0.26100.1' -and $broken.error -match 'issue #15') `
        "root='$($broken.root)' error='$($broken.error)'"

    $good = getWdkContentRoot -searchRoots @($goodProject) -architecture x64
    Write-Row "C2" "a nuget WDK that resolves is chosen, and the rule that answered is named" `
        ($good.root -and ($good.root -eq $goodC) -and $good.rule -match 'nuget WDK package Microsoft.Windows.WDK.x64.10.0.28000.2526') `
        "root='$($good.root)' rule='$($good.rule)'"

    $sdkOnly = Test-WdkContentRoot -Root $brokenC
    Write-Row "C2" "a root holding Include but no km/um tree is rejected: a Windows SDK is not a WDK root" `
        ((-not $sdkOnly.valid) -and ($sdkOnly.missing -join ' ') -match 'km') `
        "valid=$($sdkOnly.valid) missing=$($sdkOnly.missing -join '; ')"

    $named = getWdkContentRoot -explicitRoot (Join-Path $brokenProject 'nope') -registryRoot $goodC
    Write-Row "C2" "an explicitly named root that does not resolve fails by name instead of falling through to a root that does" `
        ((-not $named.root) -and $named.error -match '-wdkContentRoot') `
        "root='$($named.root)' error='$($named.error)'"
}
finally {
    Remove-Item -Path $wdkRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output "== C3: project identification =="
$run = Invoke-FixtureBuild
Write-Row "C3" "a directory holding both Stub.vcxproj and Cargo.toml resolves to Cargo.toml under -buildSystem cargo" `
    ($run.Output -match 'buildtest-rust\\Cargo\.toml') `
    "resolved path not found in the build.ps1 output"

$run = Invoke-FixtureBuild -Mode default
Write-Row "C3" "the same directory resolves to Stub.vcxproj under the default (msbuild) build system" `
    ($run.Output -match 'Stub\.vcxproj') `
    "resolved path not found in the build.ps1 output (the stub project is not buildable; only resolution is asserted)"

# Inference: a directory with a Cargo.toml and no MSBuild project is read as
# cargo when -buildSystem was not given, and says so. The fixture is copied
# (minus Stub.vcxproj) so the case is exercised without a second checked-in
# crate to keep in step with this one.
$cargoOnly = Join-Path ([System.IO.Path]::GetTempPath()) ("buildtest-rust-only-" + [System.Guid]::NewGuid().ToString("N"))
$null = New-Item -ItemType Directory -Path $cargoOnly -Force
try {
    foreach ($item in @('Cargo.toml','Cargo.lock','build.rs','src','.cargo','inc','allowed-warnings.json')) {
        Copy-Item -Path (Join-Path $fixturePath $item) -Destination $cargoOnly -Recurse -Force
    }
    $inferred = Invoke-FixtureBuild -ProjectPath $cargoOnly -Mode default
    Write-Row "C3" "a directory holding only a Cargo.toml is built as cargo when -buildSystem is not given, and the run says it inferred" `
        ($inferred.Code -eq 0 -and $inferred.Output -match 'build system: cargo \(inferred' -and `
            $inferred.Argv -match 'wdk build --target-arch amd64') `
        ("exit $($inferred.Code); argv '$($inferred.Argv.Trim())'")

    $stated = Invoke-FixtureBuild -ProjectPath $cargoOnly -Mode msbuild
    Write-Row "C3" "the same directory is refused, not quietly built as cargo, when -buildSystem msbuild is stated" `
        ($stated.Code -ne 0 -and $stated.Argv -eq "" -and $stated.Output -match 'No msbuild projects found') `
        ("exit $($stated.Code); cargo invoked: $($stated.Argv -ne '')")

    $explicit = Invoke-FixtureBuild
    Write-Row "C3" "-buildSystem cargo in a mixed directory is reported as stated, not as inferred" `
        (($explicit.Output -match 'build system: cargo') -and ($explicit.Output -notmatch 'inferred')) `
        "the build-system line reported an inference, or dropped the build system"
}
finally {
    Remove-Item -Path $cargoOnly -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output "== C4: the same log artefacts =="
$run = Invoke-FixtureBuild
$mainLog = Join-Path $logs "Build_Release_x64.log"
$warnLog = Join-Path $logs "Build_Release_x64_warnings.log"
$errLog = Join-Path $logs "Build_Release_x64_errors.log"
Write-Row "C4" "<target>_<config>_<platform>.log carries the captured stream and the command" `
    ((Test-Path $mainLog) -and ((Get-Content $mainLog -Raw) -match 'cargo wdk build --target-arch amd64') -and `
        ((Get-Content $mainLog -Raw) -match 'INFO Running cargo build')) `
    "main log missing or missing the command / packaging narration"
Write-Row "C4" "_warnings.log carries the diagnostic blocks, not the INFO narration" `
    ((Test-Path $warnLog) -and ((Get-Content $warnLog -Raw) -match 'warning: unused variable: buildtest_fixture_warning') -and `
        ((Get-Content $warnLog -Raw) -notmatch 'INFO Running cargo build')) `
    "warning log missing or carrying narration"
Write-Row "C4" "no _errors.log is left behind by a clean run" `
    (-not (Test-Path $errLog)) "errors log still present after a clean run"

$env:BUILDTEST_RUST_FAIL = "1"
$failed = Invoke-FixtureBuild
Remove-Item Env:\BUILDTEST_RUST_FAIL -ErrorAction SilentlyContinue
Write-Row "C4" "a failing run writes all three logs" `
    ((Test-Path $mainLog) -and (Test-Path $warnLog) -and (Test-Path $errLog) -and `
        ((Get-Content $errLog -Raw) -match 'error: fixture build failure')) `
    "one of the three logs is missing or the error block did not land"

$run = Invoke-FixtureBuild
Write-Row "C4" "a later run clears rather than appends" `
    (-not (Test-Path $errLog)) "the previous run's errors log survived a clean run"

Write-Output "== C5: one warning policy =="
# The negative case needs an allow-list without the fixture's warning, so the
# checked-in file is replaced for the duration and then restored from a byte
# copy: `Set-Content` would rewrite its line endings and leave the tree dirty,
# which is exactly the kind of false signal a contract test must not produce.
$allowedBackup = Join-Path ([System.IO.Path]::GetTempPath()) ("allowed-warnings-" + [System.Guid]::NewGuid().ToString("N") + ".json")
Copy-Item -Path $allowedWarnings -Destination $allowedBackup -Force
try {
    Write-Row "C5" "an allow-listed warning passes (read through filterWarnings)" `
        ($run.Code -eq 0 -and ((Get-Content $warnLog -Raw) -match 'buildtest_fixture_warning')) `
        ("exit $($run.Code); warning present: $((Get-Content $warnLog -Raw) -match 'buildtest_fixture_warning')")

    @'
{
    "allowedWarnings": [
        "warning: user-defined alias .wdk. is shadowing an external subcommand",
        "= note: this was previously accepted but will become a hard error"
    ]
}
'@ | Set-Content $allowedWarnings -Force
    $run = Invoke-FixtureBuild
    Write-Row "C5" "the same warning not allow-listed fails the build" `
        ($run.Code -ne 0 -and $run.Output -match 'unexpected warnings' -and $run.Output -match 'buildtest_fixture_warning') `
        ("exit $($run.Code)")
}
finally {
    Copy-Item -Path $allowedBackup -Destination $allowedWarnings -Force
    Remove-Item -Path $allowedBackup -Force -ErrorAction SilentlyContinue
}

Write-Output "== C6: one exit contract =="
$run = Invoke-FixtureBuild
Write-Row "C6" "a successful build exits 0" ($run.Code -eq 0) ("exit $($run.Code)")

$env:BUILDTEST_RUST_FAIL = "1"
$run = Invoke-FixtureBuild
Remove-Item Env:\BUILDTEST_RUST_FAIL -ErrorAction SilentlyContinue
Write-Row "C6" "a failing build exits non-zero" ($run.Code -ne 0) ("exit $($run.Code)")
Write-Row "C6" "the failing run's own log does not read as success" `
    (((Get-Content $mainLog -Raw) -match 'fixture build failure') -and ((Get-Content $mainLog -Raw) -notmatch 'staged ')) `
    "the failing run's log is missing the error or still reads as a staged success"

Write-Output "== C7: version inputs from the framework, once =="
$run = Invoke-FixtureBuild -Extra @{ buildNumber = 7 }
$ntverpText = if (Test-Path $ntverp) { Get-Content $ntverp -Raw } else { "" }
Write-Row "C7" "inc/version.props 2.3.4 plus -buildNumber 7 produces ntverp.h 2.3.4.7" `
    (($ntverpText -match '#define VER_PRODUCTMAJORVERSION 2') -and ($ntverpText -match '#define VER_PRODUCTMINORVERSION 3') -and `
        ($ntverpText -match '#define VER_PRODUCTBUILD 4') -and ($ntverpText -match '#define VER_PRODUCTBUILD_QFE 7')) `
    "ntverp.h does not carry 2.3.4.7"
$stampinfText = if (Test-Path $stampinfRecord) { (Get-Content $stampinfRecord -Raw).Trim() } else { "" }
Write-Row "C7" "STAMPINF_VERSION=2.3.4.7 is handed to the build" `
    ($stampinfText -eq "2.3.4.7") "build saw '$stampinfText'"

$run = Invoke-FixtureBuild -Extra @{ buildNumber = 0 }
$stampinfText = if (Test-Path $stampinfRecord) { (Get-Content $stampinfRecord -Raw).Trim() } else { "" }
Write-Row "C7" "-buildNumber 0 passes no STAMPINF_VERSION at all" `
    ($stampinfText -eq "UNSET") "build saw '$stampinfText'"

Write-Output "== C8: one output layout =="
$run = Invoke-FixtureBuild
$stagedMatch = [regex]::Match($run.Output, 'staged \S+ to (bin\\Release\\x64\\buildtest_rust|[A-Za-z]:\\[^\r\n]*bin\\Release\\x64\\buildtest_rust)')
$stagedPath = if ($stagedMatch.Success) { $stagedMatch.Groups[1].Value } else { "" }
Write-Row "C8" "the artefact is staged at bin/<Configuration>/<Platform>/<name>/ and the logged path exists" `
    ($stagedPath -ne "" -and (Test-Path $stagedPath) -and (Test-Path (Join-Path $stagedPath 'package.txt'))) `
    "staged path reported as '$stagedPath'"

Write-Output "== C9: analysis is real or refused =="
foreach ($refusal in @(
        @{ name = "-codeql"; extra = @{ codeql = $true } },
        @{ name = "-dvl"; extra = @{ dvl = $true } })) {
    $run = Invoke-FixtureBuild -Extra $refusal.extra
    $codeQlLogs = @(Get-ChildItem -Path $logs -Filter "CodeQL_*.log" -ErrorAction SilentlyContinue)
    Write-Row "C9" "$($refusal.name) is refused with a named error, no cargo invocation and no CodeQL log" `
        ($run.Code -ne 0 -and $run.Argv -eq "" -and $codeQlLogs.Count -eq 0 -and $run.Output -match 'refused with -buildSystem cargo') `
        ("exit $($run.Code); cargo invoked: $($run.Argv -ne ''); CodeQL logs: $($codeQlLogs.Count)")
}

$rows | ConvertTo-Json -Depth 4 | Set-Content $resultsFile -Force
$passed = @($rows | Where-Object { $_.passed }).Count
Write-Output ("-- cargo contract: $passed of $($rows.Count) assertions passed; rows in $resultsFile")
if (-not $script:status) {
    Write-Output "-- cargo contract FAILED"
    exit 1
}
Write-Output "-- cargo contract passed"
exit 0
