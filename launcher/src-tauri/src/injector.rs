//! Starts gta_sa.exe for SA-MP. Nothing is injected: `warzone.asi` in the GTA
//! folder (loaded by the game's ASI loader) reads the environment variables set
//! here and loads samp.dll / omp-client.dll from inside the game. See
//! warzone-client/src/lib.rs.
#[cfg(target_os = "windows")]
use log::info;
#[cfg(target_os = "windows")]
use std::path::{Path, PathBuf};
#[cfg(target_os = "windows")]
use std::process::{Command, Stdio};

#[cfg(target_os = "windows")]
use crate::{constants::*, errors::*};

/// Files the in-game loader needs next to gta_sa.exe. vorbisHooked.dll is the
/// original vorbisFile.dll kept by the ASI loader.
#[cfg(target_os = "windows")]
const ASI_LOADER_FILES: [&str; 3] = [WARZONE_ASI, "vorbisFile.dll", "vorbisHooked.dll"];

#[cfg(not(target_os = "windows"))]
pub async fn run_samp(
    _name: &str,
    _ip: &str,
    _port: i32,
    _executable_dir: &str,
    _dll_path: &str,
    _omp_file: &str,
    _splash_path: &str,
    _password: &str,
    _custom_game_exe: &str,
) -> Result<u32> {
    Ok(0)
}

#[cfg(target_os = "windows")]
pub async fn run_samp(
    name: &str,
    ip: &str,
    port: i32,
    executable_dir: &str,
    dll_path: &str,
    omp_file: &str,
    splash_path: &str,
    password: &str,
    custom_game_exe: &str,
) -> Result<u32> {
    for file in ASI_LOADER_FILES {
        if !Path::new(executable_dir).join(file).is_file() {
            return Err(LauncherError::FileSystem(format!(
                "{} not found in the GTA folder; verify the client files",
                file
            )));
        }
    }

    let samp_dll = PathBuf::from(dll_path).canonicalize().map_err(|e| {
        LauncherError::FileSystem(format!("samp.dll not found {}: {}", dll_path, e))
    })?;
    let omp_dll = if omp_file.is_empty() {
        None
    } else {
        Some(PathBuf::from(omp_file).canonicalize().map_err(|e| {
            LauncherError::FileSystem(format!("omp-client.dll not found {}: {}", omp_file, e))
        })?)
    };

    // Prepare the command to spawn the executable
    let target_game_exe = if custom_game_exe.len() > 0 {
        custom_game_exe.to_string()
    } else {
        GTA_SA_EXECUTABLE.to_string()
    };

    let exe_path = PathBuf::from(executable_dir).join(&target_game_exe);

    let exe_path = exe_path.canonicalize().map_err(|e| {
        LauncherError::Process(format!("Invalid executable path {:?}: {}", exe_path, e))
    })?;

    let mut cmd = Command::new(&exe_path);

    let mut ready_for_exec = cmd
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .current_dir(executable_dir)
        .arg("-c")
        .arg("-n")
        .arg(name)
        .arg("-h")
        .arg(ip)
        .arg("-p")
        .arg(format!("{}", port));

    if !password.is_empty() {
        ready_for_exec = ready_for_exec.arg("-z").arg(password);
    }

    // Read by warzone.asi; WZ_SAMP_DLL is what makes it load SA-MP at all.
    ready_for_exec = ready_for_exec.env("WZ_SAMP_DLL", strip_unc(&samp_dll));
    ready_for_exec = match &omp_dll {
        Some(p) => ready_for_exec.env("WZ_OMP_DLL", strip_unc(p)),
        None => ready_for_exec.env_remove("WZ_OMP_DLL"),
    };

    if !splash_path.is_empty() {
        ready_for_exec = ready_for_exec.env("WARZONE_SPLASH_PATH", splash_path);
    }

    // Launcher-auth beacon (RakNet RPC 222) enabled for games launched through
    // the Warzone Launcher. Clear any stray WZ_NET_DISABLE so it can't be turned
    // off by inherited environment.
    ready_for_exec = ready_for_exec
        .env("WZ_NET_ENABLE", "1")
        .env_remove("WZ_NET_DISABLE");

    let process = ready_for_exec.current_dir(executable_dir).spawn();

    match process {
        Ok(child) => {
            let pid = child.id();
            info!(
                "[run_samp] started gta_sa.exe {} (samp: {}, omp: {})",
                pid,
                samp_dll.display(),
                omp_dll.as_ref().map(|p| p.display().to_string()).unwrap_or_default()
            );
            Ok(pid)
        }
        Err(e) => {
            info!("[injector.rs] Process creation failed: {}", e);

            match e.raw_os_error() {
                Some(ERROR_ELEVATION_REQUIRED) => Err(LauncherError::AccessDenied(
                    "Unable to open game process".to_string(),
                )),
                Some(ERROR_ACCESS_DENIED) => Err(LauncherError::AccessDenied(
                    "Unable to open game process".to_string(),
                )),
                _ => Err(LauncherError::Process(format!(
                    "Failed to spawn process: {}",
                    e
                ))),
            }
        }
    }
}

/// canonicalize() returns `\\?\C:\...`; LoadLibraryW handles it, but keep the
/// plain form so the paths in warzone-client.log stay readable.
#[cfg(target_os = "windows")]
fn strip_unc(path: &Path) -> String {
    let s = path.to_string_lossy();
    s.strip_prefix(r"\\?\").unwrap_or(&s).to_string()
}
