# The cargo (Rust) contract - internal

Maintainer documentation for the `-buildSystem cargo` path in
[build.ps1](../build.ps1). It is here, not in
[build.md](../build.md), because [build.md](../build.md) is the help page for the
`build.ps1` script: it tells a caller what to type. This file records the design
contract behind that path - the nine elements, what each one means, how each is
asserted, and what the assertion cannot reach. That is a maintainer's concern, not a
help topic.

The user-facing description, the examples and the two parameters that matter on the
command line (`-buildSystem`, `-libclangPath`) stay in
[build.md, "Rust (cargo) builds"](../build.md#rust-cargo-builds).

## The contract

`-buildSystem cargo` gives a Rust project the same nine-element contract the MSBuild
path gives a Visual Studio project. This is the definition of "supports Rust builds":
every row is checkable, and [tests/test-rust.ps1](../tests/test-rust.ps1) asserts one
row per element against [tests/buildtest-rust](../tests/buildtest-rust).

| # | Contract element | cargo path |
|---|---|---|
| **C1** | **One vocabulary** | `-configurations` -> `--profile` (`Release`->`release`, `Debug`->`dev`), `-platforms` -> `--target-arch` (`x64`->`amd64`, `ARM64`->`arm64`), `-target` -> `cargo wdk build\|clean`. Refused by name: `-properties`, `-platforms x86\|Win32`, an unknown `-configurations`/`-target`. `-toolset` is **not** refused: it is the toolchain hint that locates the components cargo does not ship (C2), and it selects no compiler. |
| **C2** | **Environment is resolved, not assumed** | No Visual Studio environment at all; the compiler is pinned in the project's `rust-toolchain.toml`. `-libclangPath` is validated up front and exported as `LIBCLANG_PATH`, because `wdk-sys` and `htsvsp-abi` run bindgen and bindgen aborts without libclang. When `-toolset` names a toolchain, [cargoEnv.ps1](../cargoEnv.ps1) resolves the three inputs cargo does not supply - libclang, the SDK signing tools, and the WDK content root - validates each, reports the rule that answered, and a WDK nuget package that does not resolve stops the build by name rather than falling back to the machine's WDK (issue #15). |
| **C3** | **Project identification** | `Cargo.toml` joins the discovery list, and the file is chosen by `-buildSystem`, so a directory holding both a `.vcxproj` and a `Cargo.toml` resolves per build system rather than per directory order. When `-buildSystem` is omitted, a directory with no MSBuild project and a `Cargo.toml` is built as cargo and the run says `build system: cargo (inferred: ...)`; a mixed directory stays msbuild. |
| **C4** | **The same log artefacts** | `<target>_<config>_<platform>.log` (the captured stream, stdout and stderr, plus the command line), `..._errors.log` and `..._warnings.log` (the diagnostic blocks), all cleared per run. |
| **C5** | **One warning policy** | The same `allowed-warnings.json`, read by the same `filterWarnings`, decides whether an unexpected warning fails the build. |
| **C6** | **One exit contract** | The cargo exit code is the script's exit code, and a failed run leaves no log that reads as success. |
| **C7** | **Version inputs come from the framework, once** | The same `$buildNumber` -> the same `versionfiles.ps1` -> the same `inc/ntverp.h`, and `STAMPINF_VERSION=M.m.p.<n>` for stampinf. With `n = 0` no `STAMPINF_VERSION` is exported, and cargo-wdk clock-stamps the INF. |
| **C8** | **One output layout** | The `*_package` folder cargo-wdk writes is staged into `bin/<Configuration>/<Platform>/<name>/`, and the staged path is logged. |
| **C9** | **Analysis is real or refused** | `-codeql` and `-dvl` are refused with a named error: the CodeQL C/C++ extractor cannot see Rust and cargo-wdk offers no hook to hand it a build, so the analysis would report clean on nothing. |

Deliberately **not** covered, each with a home elsewhere: CAB creation and the symbol
store stay MSBuild `AfterTargets` hooks until a Rust package needs them; `cargo test`
stays a CI step, as the gtest run is today; ARM64 is a **build-only** gate -
`-platforms all` builds `x64` then `ARM64`, both staged, but ARM64 is never run against
a device and carries no support claim (R20).

## What the fixture does not prove

`tests/buildtest-rust` is a plain crate - no WDK, no bindgen, no `cargo-wdk`
dependency - which impersonates `cargo wdk` through a cargo alias, so the whole
contract is testable on a CI runner with nothing installed but the Rust toolchain. The
other half of the contract - a real UMDF package built, packaged, `infverif`'d, signed
and installed - cannot run there and is the consuming project's own gate.

## Where the environment half is asserted

C2 has two halves. The first is asserted by `tests/test-rust.ps1`: a `-libclangPath` that
does not exist fails up front naming the parameter, before cargo runs; no `-toolset` means
no resolution at all (the environment is used as inherited, which is what keeps the file
hermetic); `-toolset` reaches the resolution instead of being refused; `cargo wdk` is read
from `cargo --list` so a project alias counts as available and the fixture installs nothing;
and the WDK content root rules are asserted against fabricated package trees - a nuget root
whose `Include`/`Lib` do not resolve fails by name (issue #15), one that resolves is chosen
and names its rule, an Include tree without `km`/`um` is rejected as an SDK rather than a
WDK, and a root someone named explicitly fails by name instead of falling through.

The second half - that a real libclang is found and used, and that the SDK signing tools and
a real WDK content root reach the build - cannot be asserted on a bare runner, because the
fixture never runs bindgen and never signs. It belongs to the consuming project's gate: the
driver repository's Rust job builds, signs and packages a real UMDF driver against this
contract, with [cargoEnv.ps1](../cargoEnv.ps1) resolving the toolchain it signs with.
