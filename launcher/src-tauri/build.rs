fn main() {
  // Embed the MD5 of the warzone.asi built alongside this launcher, so the script
  // whitelist accepts it even before mods/updates/updates.json on R2 lists it.
  // npm run start/release build the ASI (copy:warzone-client) before this runs.
  let asi = std::path::Path::new("../client-mods/updates/warzone.asi");
  println!("cargo:rerun-if-changed={}", asi.display());
  let hash = std::fs::read(asi)
    .map(|bytes| format!("{:x}", md5::compute(bytes)))
    .unwrap_or_default();
  println!("cargo:rustc-env=WZ_ASI_MD5={}", hash);

  tauri_build::build()
}
