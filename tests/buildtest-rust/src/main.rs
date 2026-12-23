// The fixture's build tool: a stand-in for `cargo wdk`.
//
// build.ps1 invokes `cargo wdk build --target-arch <arch> --profile <profile>` and
// `cargo wdk clean`, which .cargo/config.toml aliases onto `cargo run --quiet --`, so
// this program receives that argument vector verbatim. It therefore:
//
//   * records the argument vector, so the test asserts the mapping the framework
//     really applied (C1) instead of the mapping it intended;
//   * emits one diagnostic block at column 0 on stderr, in rustc's shape, so the
//     framework's stream split and filterWarnings can be asserted for real (C4/C5);
//   * writes a `*_package` directory the way cargo-wdk does, so staging into
//     bin/<config>/<platform>/<name>/ is exercised end to end (C8);
//   * can fail on demand, which is how the exit contract is asserted (C6).
//
// Everything it writes goes next to the manifest, using CARGO_MANIFEST_DIR, so the
// records never depend on the caller's working directory.

use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

fn record(name: &str, text: &str) {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(name);
    let previous = fs::read_to_string(&path).unwrap_or_default();
    fs::write(&path, format!("{}{}", previous, text)).expect("write fixture record");
}

fn package_dir(arch: &str, profile: &str) -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("target")
        .join(arch)
        .join(profile)
        .join("buildtest_rust_package")
}

fn main() -> ExitCode {
    let verb = env::args().nth(1).unwrap_or_default();
    let rest: Vec<String> = env::args().skip(2).collect();

    let mut profile = String::from("release");
    let mut arch = String::from("amd64");
    let mut index = 0;
    while index < rest.len() {
        match rest[index].as_str() {
            "--profile" if index + 1 < rest.len() => {
                profile = rest[index + 1].clone();
                index += 2;
            }
            "--target-arch" if index + 1 < rest.len() => {
                arch = rest[index + 1].clone();
                index += 2;
            }
            _ => index += 1,
        }
    }

    // C1: what the build tool was actually handed.
    record(
        "argv-record.txt",
        &format!("wdk {} --target-arch {} --profile {}\n", verb, arch, profile),
    );

    // C4/C5: one diagnostic block, header at column 0, continuation lines indented.
    eprintln!("warning: unused variable: buildtest_fixture_warning");
    eprintln!(" --> src/main.rs:1:1");
    eprintln!("  = note: `#[warn(unused_variables)]` on by default");
    eprintln!();
    eprintln!("warning: `buildtest-rust` (bin \"buildtest-rust\") generated 1 warning");

    match verb.as_str() {
        "clean" => {
            let package = package_dir(&arch, &profile);
            if package.is_dir() {
                let _ = fs::remove_dir_all(&package);
            }
            println!("INFO Running cargo wdk clean");
            ExitCode::SUCCESS
        }
        "build" => {
            if env::var("BUILDTEST_RUST_FAIL").is_ok() {
                // C6: a failing build, with the diagnostic landing on stderr where
                // cargo's rendered diagnostics land.
                eprintln!("error: fixture build failure injected by BUILDTEST_RUST_FAIL");
                eprintln!("error: could not compile `buildtest-rust` (bin) due to 1 previous error");
                return ExitCode::from(1);
            }
            let package = package_dir(&arch, &profile);
            fs::create_dir_all(&package).expect("create package dir");
            fs::write(
                package.join("package.txt"),
                format!("buildtest-rust {} {}\n", arch, profile),
            )
            .expect("write package.txt");
            println!("INFO Running cargo build");
            println!("INFO Packaging driver buildtest-rust ({})", arch);
            println!("INFO Running infverif");
            ExitCode::SUCCESS
        }
        other => {
            eprintln!("error: unknown fixture verb '{}'", other);
            ExitCode::from(2)
        }
    }
}

// keep the unused-import warning out of the fixture's own build, so the only
// diagnostic in the captured stream is the one the test asserts on.
#[allow(dead_code)]
fn unused_path_helper(_p: &Path) {}
