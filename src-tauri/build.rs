fn main() {
    #[cfg(target_os = "windows")]
    if std::env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc") {
        println!("cargo:rustc-link-arg=/MANIFESTDEPENDENCY:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'");
    }
    #[cfg(target_os = "macos")]
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("macos") {
        build_island();
    }
    tauri_build::build();
}

#[cfg(target_os = "macos")]
fn build_island() {
    use std::{env, path::Path, process::Command};

    let out = env::var("OUT_DIR").unwrap();
    let arch = match env::var("CARGO_CFG_TARGET_ARCH").unwrap().as_str() {
        "aarch64" => "arm64",
        "x86_64" => "x86_64",
        _ => panic!("Unsupported macOS architecture"),
    };
    println!("cargo:rerun-if-changed=macos/Island");
    println!("cargo:rerun-if-changed=macos/build-island.sh");
    let status = Command::new("bash")
        .args(["macos/build-island.sh", &out, arch])
        .status()
        .expect("Could not invoke the Swift build");
    assert!(status.success(), "Island Swift build failed");
    let compiler = Command::new("xcrun")
        .args(["--find", "swiftc"])
        .output()
        .unwrap();
    let compiler = String::from_utf8(compiler.stdout).unwrap();
    let toolchain = Path::new(compiler.trim())
        .parent()
        .unwrap()
        .parent()
        .unwrap();
    println!(
        "cargo:rustc-link-search=native={}",
        toolchain.join("lib/swift/macosx").display()
    );
    println!("cargo:rustc-link-search=native=/usr/lib/swift");
    println!("cargo:rustc-link-search=native={out}");
    println!("cargo:rustc-link-lib=static=AntigravityIsland");
}
