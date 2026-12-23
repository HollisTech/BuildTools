// Fixture build script for C7.
//
// The framework must hand the version to the build, not merely write it into a
// header: htsCommon.props stamps the INF through STAMPINF_VERSION, which stampinf
// reads for itself when cargo-wdk passes no -v. So this script records the variable
// it was actually given, and the test reads that file. A missing header alone would
// not prove the handoff.
//
// rerun-if-env-changed is what makes the record trustworthy across runs: without it
// cargo would not re-run this script when only the variable changed, and the test
// would read a stale record.

use std::env;
use std::fs;
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-env-changed=STAMPINF_VERSION");

    let value = env::var("STAMPINF_VERSION").unwrap_or_else(|_| String::from("UNSET"));
    let record = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("stampinf-record.txt");
    fs::write(record, format!("{}\n", value)).expect("write stampinf-record.txt");
}
