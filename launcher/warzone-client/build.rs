use std::path::PathBuf;

fn main() {
    let manifest_dir = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR"));
    let out_dir = PathBuf::from(std::env::var("OUT_DIR").expect("OUT_DIR"));

    let banner = manifest_dir.join("..").join("banner.png");
    let staged = manifest_dir.join("assets").join("splash.png");

    // banner.png is the source of truth; fall back to the staged asset.
    let source = if banner.is_file() {
        banner.clone()
    } else {
        staged.clone()
    };

    if !source.is_file() {
        panic!("missing banner.png and assets/splash.png - run: npm run stage:warzone-banner");
    }

    // Copy into OUT_DIR so include_bytes! tracks it as a crate dependency and
    // the DLL is rebuilt whenever the banner changes.
    let dest = out_dir.join("splash.png");
    std::fs::copy(&source, &dest).expect("copy splash into OUT_DIR");

    println!("cargo:rerun-if-changed={}", banner.display());
    println!("cargo:rerun-if-changed={}", staged.display());

    // Optional NV loop sound. Drop launcher/nvsound.wav to enable it; when it is
    // missing we embed an empty placeholder so the crate still compiles.
    let sound = manifest_dir.join("..").join("nvsound.wav");
    let sound_dest = out_dir.join("nvsound.wav");
    if sound.is_file() {
        std::fs::copy(&sound, &sound_dest).expect("copy nvsound.wav into OUT_DIR");
    } else {
        std::fs::write(&sound_dest, []).expect("write empty nvsound placeholder");
    }
    println!("cargo:rerun-if-changed={}", sound.display());
}
