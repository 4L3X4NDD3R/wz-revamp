use crate::constants::{DATA_DIR_NAME, OMP_CLIENT_DLL};
use crate::errors::{LauncherError, Result};
use log::info;
use std::fs;
use std::path::{Path, PathBuf};

const WARZONE_SUBDIR: &str = "warzone";
const LEGACY_CLIENT_DLL_NAME: &str = "warzone-client.dll";
const SPLASH_NAME: &str = "splash.png";

fn launcher_data_roots() -> Result<Vec<PathBuf>> {
    use dirs_next::data_local_dir;
    let base = data_local_dir()
        .ok_or_else(|| LauncherError::InternalError("appdata dir missing".to_string()))?;
    Ok(vec![base.join(DATA_DIR_NAME)])
}

const SPLASH_HIDE_NAME: &str = "splash_hide";
/// Diagnostic marker that makes warzone-client skip the D3D9 Present hook entirely
/// (see warzone-client/src/d3d9.rs). Cleared on every launch so the in-game splash
/// is always enabled when entering through the Warzone Launcher.
const NO_HOOK_NAME: &str = "no_hook";

pub fn warzone_data_dir() -> Result<PathBuf> {
    let roots = launcher_data_roots()?;
    Ok(roots[0].join(WARZONE_SUBDIR))
}

pub fn clear_in_game_splash_hide_signal() -> Result<()> {
    let path = warzone_data_dir()?.join(SPLASH_HIDE_NAME);
    if path.is_file() {
        fs::remove_file(&path).map_err(|e| {
            LauncherError::FileSystem(format!("failed to clear splash hide signal: {}", e))
        })?;
    }
    Ok(())
}

/// Remove the diagnostic `no_hook` marker so the splash Present hook runs.
pub fn clear_no_hook_marker() -> Result<()> {
    for root in launcher_data_roots()? {
        let path = root.join(WARZONE_SUBDIR).join(NO_HOOK_NAME);
        if path.is_file() {
            fs::remove_file(&path).map_err(|e| {
                LauncherError::FileSystem(format!("failed to clear no_hook marker: {}", e))
            })?;
            info!("cleared no_hook marker at {}", path.display());
        }
    }
    Ok(())
}

pub fn signal_in_game_splash_hide() -> Result<()> {
    let dir = warzone_data_dir()?;
    fs::create_dir_all(&dir).ok();
    fs::write(dir.join(SPLASH_HIDE_NAME), b"1").map_err(|e| {
        LauncherError::FileSystem(format!("failed to write splash hide signal: {}", e))
    })?;
    Ok(())
}

/// Resolve the open.mp client DLL that warzone.asi loads (same layout as the stock OMP launcher).
pub fn resolve_omp_client_for_inject(gta_dir: &str, omp_file_hint: &str) -> Result<PathBuf> {
    let mut candidates: Vec<PathBuf> = Vec::new();

    if !omp_file_hint.is_empty() {
        candidates.push(PathBuf::from(omp_file_hint));
    }

    for root in launcher_data_roots()? {
        candidates.push(root.join("omp").join(OMP_CLIENT_DLL));
    }

    candidates.push(PathBuf::from(gta_dir).join(OMP_CLIENT_DLL));

    for path in candidates {
        if path.is_file() {
            info!("omp-client inject path: {}", path.display());
            return Ok(path);
        }
    }

    Err(LauncherError::FileSystem(
        "omp-client.dll not found. Sync client files from the launcher or download open.mp first."
            .to_string(),
    ))
}

fn resolve_bundled_file(name: &str) -> Option<PathBuf> {
    let exe = std::env::current_exe().ok()?;
    let dir = exe.parent()?;
    for rel in [
        PathBuf::from(name),
        PathBuf::from("resources").join(name),
        PathBuf::from("extra").join(name),
        PathBuf::from("resources").join("extra").join(name),
        PathBuf::from("..").join("..").join(name),
    ] {
        let candidate = dir.join(rel);
        if candidate.is_file() {
            return candidate.canonicalize().ok();
        }
    }
    if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
        let candidate = PathBuf::from(manifest_dir).join(name);
        if candidate.is_file() {
            return candidate.canonicalize().ok();
        }
    }
    None
}

fn bundled_splash_candidates() -> Vec<PathBuf> {
    let mut paths = Vec::new();
    if let Some(p) = resolve_bundled_file("warzone-splash.png") {
        paths.push(p);
    }
    if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
        let base = PathBuf::from(&manifest_dir);
        for rel in ["../banner.png", "../public/warzone-banner.png"] {
            let candidate = base.join(rel);
            if candidate.is_file() {
                paths.push(candidate);
            }
        }
    }
    paths
}

fn copy_if_newer(src: &Path, dest: &Path) -> Result<()> {
    if !src.is_file() {
        return Err(LauncherError::FileSystem(format!(
            "source file missing: {}",
            src.display()
        )));
    }
    if let Some(parent) = dest.parent() {
        fs::create_dir_all(parent).map_err(|e| {
            LauncherError::FileSystem(format!("failed to create dir: {}", e))
        })?;
    }
    fs::copy(src, dest).map_err(|e| {
        LauncherError::FileSystem(format!("failed to copy {}: {}", src.display(), e))
    })?;
    info!("deployed {}", dest.display());
    Ok(())
}

/// samp.dll imports d3dx9_25.dll. The portable launcher does not install it
/// into System32, so it has to sit next to gta_sa.exe or LoadLibrary fails
/// and the game stays in singleplayer.
pub fn deploy_d3dx9(gta_dir: &str) -> Result<()> {
    let dest = Path::new(gta_dir).join("d3dx9_25.dll");
    if dest.is_file() {
        return Ok(());
    }

    let mut src = resolve_bundled_file("d3dx9_25.dll");
    if src.is_none() {
        if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
            let candidate = PathBuf::from(manifest_dir).join("extra").join("d3dx9_25.dll");
            if candidate.is_file() {
                src = Some(candidate);
            }
        }
    }

    let Some(src) = src else {
        return Err(LauncherError::FileSystem(
            "d3dx9_25.dll not found. SA-MP cannot start without it.".to_string(),
        ));
    };

    copy_if_newer(&src, &dest)
}

/// Prepare the splash image under %LOCALAPPDATA%/{DATA_DIR_NAME}/warzone/ and
/// clear the splash markers. The client itself is warzone.asi in the GTA folder
/// (synced from mods/updates), so no DLL is copied anywhere.
pub fn ensure_warzone_client_assets() -> Result<PathBuf> {
    let _ = clear_in_game_splash_hide_signal();
    let _ = clear_no_hook_marker();
    let dir = warzone_data_dir()?;
    fs::create_dir_all(&dir).map_err(|e| {
        LauncherError::FileSystem(format!("failed to create warzone dir: {}", e))
    })?;

    let splash_dest = dir.join(SPLASH_NAME);

    // Older launchers copied warzone-client.dll here for injection.
    let _ = fs::remove_file(dir.join(LEGACY_CLIENT_DLL_NAME));

    let mut splash_src: Option<PathBuf> = None;
    for candidate in bundled_splash_candidates() {
        if candidate.is_file() {
            splash_src = Some(candidate);
            break;
        }
    }
    // Optional: warzone.asi embeds its own splash image and only uses this file
    // as an override. A portable exe run outside the install dir has no copy.
    match splash_src {
        Some(src) => {
            if let Err(e) = copy_if_newer(&src, &splash_dest) {
                log::warn!("splash copy failed, using embedded image: {}", e);
            }
        }
        None => log::warn!("warzone-splash.png not bundled, using embedded image"),
    }

    // Migrate legacy deploy dir if it still exists.
    if let Ok(roots) = launcher_data_roots() {
        if roots.len() > 1 {
            let legacy = roots[1].join(WARZONE_SUBDIR);
            if legacy.is_dir() && legacy != dir {
                let _ = fs::remove_dir_all(&legacy);
            }
        }
    }

    info!("warzone splash ready at {}", splash_dest.display());

    Ok(splash_dest)
}

