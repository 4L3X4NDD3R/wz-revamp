use crate::{
    config, errors::LauncherError, helpers, injector, installation, samp, script_whitelist,
    warzone_client,
};
use log::{error, info, warn};
use md5::compute;
use sevenz_rust::decompress_file;
use std::fs::File;
use std::io::Read;
use std::path::Path;

#[tauri::command]
pub async fn inject(
    name: &str,
    ip: &str,
    port: i32,
    exe: &str,
    dll: &str,
    omp_file: &str,
    password: &str,
    custom_game_exe: &str,
) -> std::result::Result<(), String> {
    let actual_omp_file = if *crate::NO_OMP_FLAG.lock().unwrap() {
        ""
    } else {
        omp_file
    };

    match injector::run_samp(
        name,
        ip,
        port,
        exe,
        dll,
        actual_omp_file,
        "",
        password,
        custom_game_exe,
    )
    .await
    {
        Ok(_) => Ok(()),
        Err(e) => {
            log::warn!("{}", e);
            match e {
                LauncherError::AccessDenied(_) => {
                    return Err("need_admin".to_string());
                }
                _ => return Err(e.to_string()),
            }
        }
    }
}

#[tauri::command]
pub fn get_gtasa_path_from_samp() -> String {
    samp::get_gtasa_path()
}

#[tauri::command]
pub fn get_nickname_from_samp() -> String {
    samp::get_nickname()
}

#[tauri::command]
pub fn rerun_as_admin() -> std::result::Result<String, String> {
    // ShellExecute "runas" used to wait until the elevated process exited.
    // That left this window frozen and held the WebView profile, so the new
    // admin window could not take input. Start it, then exit immediately.
    launch_elevated_restart()
}

#[cfg(windows)]
fn launch_elevated_restart() -> std::result::Result<String, String> {
    use std::os::windows::ffi::OsStrExt;
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Com::{
        CoInitializeEx, COINIT_APARTMENTTHREADED, COINIT_DISABLE_OLE1DDE,
    };
    use windows_sys::Win32::UI::Shell::{
        ShellExecuteExW, SEE_MASK_NOASYNC, SEE_MASK_NOCLOSEPROCESS, SHELLEXECUTEINFOW,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::SW_SHOWNORMAL;

    let exe = std::env::current_exe().map_err(|e| format!("Failed to get current executable path: {}", e))?;
    let dir = exe.parent().map(|path| path.to_path_buf());

    let to_wide = |value: &std::ffi::OsStr| -> Vec<u16> {
        value.encode_wide().chain(std::iter::once(0)).collect()
    };
    let exe_wide = to_wide(exe.as_os_str());
    let dir_wide = dir.as_ref().map(|path| to_wide(path.as_os_str()));
    let verb: Vec<u16> = "runas".encode_utf16().chain(std::iter::once(0)).collect();
    let params: Vec<u16> = "--elevated-restart"
        .encode_utf16()
        .chain(std::iter::once(0))
        .collect();

    unsafe {
        let _ = CoInitializeEx(
            std::ptr::null(),
            (COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE) as u32,
        );

        let mut info: SHELLEXECUTEINFOW = std::mem::zeroed();
        info.cbSize = std::mem::size_of::<SHELLEXECUTEINFOW>() as u32;
        info.fMask = SEE_MASK_NOASYNC | SEE_MASK_NOCLOSEPROCESS;
        info.lpVerb = verb.as_ptr();
        info.lpFile = exe_wide.as_ptr();
        info.lpParameters = params.as_ptr();
        info.lpDirectory = dir_wide
            .as_ref()
            .map(|value| value.as_ptr())
            .unwrap_or(std::ptr::null());
        info.nShow = SW_SHOWNORMAL;

        if ShellExecuteExW(&mut info) == 0 {
            return Err("Failed to restart as administrator".to_string());
        }
        if info.hProcess != 0 {
            CloseHandle(info.hProcess);
        }
    }

    std::process::exit(0);
}

#[cfg(not(windows))]
fn launch_elevated_restart() -> std::result::Result<String, String> {
    Err("Administrator restart is only available on Windows".to_string())
}

#[tauri::command]
pub fn get_samp_favorite_list() -> String {
    samp::get_samp_favorite_list()
}

#[tauri::command]
pub fn resolve_hostname(hostname: String) -> std::result::Result<String, String> {
    use std::net::{IpAddr, ToSocketAddrs};

    if hostname.is_empty() {
        return Err("Hostname cannot be empty".to_string());
    }

    let addr = format!("{}:80", hostname);
    let addrs = addr
        .to_socket_addrs()
        .map_err(|e| format!("Failed to resolve hostname '{}': {}", hostname, e))?;

    for ip in addrs {
        if let IpAddr::V4(ipv4) = ip.ip() {
            return Ok(ipv4.to_string());
        }
    }

    Err(format!("No IPv4 address found for hostname '{}'", hostname))
}

#[tauri::command]
pub fn is_process_alive(pid: u32) -> bool {
    use windows_sys::Win32::Foundation::{CloseHandle, HANDLE};
    use windows_sys::Win32::System::Threading::{OpenProcess, PROCESS_QUERY_LIMITED_INFORMATION};

    unsafe {
        let handle: HANDLE = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
        if handle != 0 {
            CloseHandle(handle);
            true
        } else {
            false
        }
    }
}

#[tauri::command]
pub fn get_checksum_of_files(list: Vec<String>) -> std::result::Result<Vec<String>, String> {
    let mut result = Vec::new();

    for file in list {
        let mut f =
            File::open(&file).map_err(|e| format!("Failed to open file '{}': {}", file, e))?;

        let mut contents = Vec::new();
        f.read_to_end(&mut contents)
            .map_err(|e| format!("Failed to read file '{}': {}", file, e))?;

        let digest = compute(&contents);
        let checksum_entry = format!("{}|{:x}", file, digest);
        result.push(checksum_entry);
    }

    Ok(result)
}

#[tauri::command]
pub fn extract_7z(path: String, output_path: String) -> std::result::Result<(), String> {
    decompress_file(&path, &output_path)
        .map_err(|e| format!("Failed to extract archive '{}': {}", path, e))
}

#[tauri::command]
pub fn copy_files_to_gtasa(src: String, gtasa_dir: String) -> std::result::Result<(), String> {
    match helpers::copy_files(&src, &gtasa_dir) {
        Ok(_) => Ok(()),
        Err(e) => {
            log::warn!("{}", e);
            match e {
                LauncherError::AccessDenied(_) => {
                    return Err("need_admin".to_string());
                }
                _ => return Err(e.to_string()),
            }
        }
    }
}

#[tauri::command]
pub fn log_info(msg: &str) -> () {
    info!("Frontend info: {}", msg);
}

#[tauri::command]
pub fn log_warn(msg: &str) -> () {
    warn!("Frontend warning: {}", msg);
}

#[tauri::command]
pub fn log_error(msg: &str) -> () {
    error!("Frontend error: {}", msg);
}

// Installation commands
#[tauri::command]
pub fn check_gta_installed(path: String) -> bool {
    installation::InstallationManager::check_gta_installed(&path)
}

#[tauri::command]
pub fn is_warzone_gta_install(path: String) -> bool {
    installation::InstallationManager::is_warzone_install(&path)
}

#[tauri::command]
pub fn mark_warzone_gta_install(path: String) -> std::result::Result<(), String> {
    installation::InstallationManager::mark_warzone_install(&path).map_err(|e| e.to_string())
}

#[tauri::command]
pub fn find_gta_sa_root(root: String) -> Option<String> {
    installation::InstallationManager::find_gta_sa_root(&root)
}

#[tauri::command]
pub fn flatten_gta_wrapper(root: String) -> std::result::Result<(), String> {
    installation::InstallationManager::hoist_single_wrapper(Path::new(&root)).map_err(|e| e.to_string())
}

#[tauri::command]
pub fn select_installation_folder() -> std::result::Result<Option<String>, String> {
    installation::InstallationManager::select_installation_folder()
        .map_err(|e| e.to_string())
}

#[derive(Clone, serde::Serialize)]
struct GtaDownloadProgress {
    downloaded: u64,
    total: u64,
}

#[tauri::command]
pub async fn download_gta_rar(
    window: tauri::Window,
    url: String,
    output_path: String,
) -> std::result::Result<(), String> {
    let manager = installation::InstallationManager::new();
    manager
        .download_file_reporting(&url, Path::new(&output_path), |downloaded, total| {
            let _ = window.emit(
                "gta-download-progress",
                GtaDownloadProgress { downloaded, total },
            );
        })
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn extract_gta_rar(rar_path: String, output_dir: String) -> std::result::Result<(), String> {
    installation::InstallationManager::extract_rar_async(
        Path::new(&rar_path),
        Path::new(&output_dir),
    )
    .await
    .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn check_omp_installed(gta_path: String) -> bool {
    installation::InstallationManager::check_omp_installed(&gta_path)
}

#[tauri::command]
pub async fn download_omp_client(url: String, gta_path: String) -> std::result::Result<(), String> {
    let manager = installation::InstallationManager::new();
    manager
        .download_omp_client(&url, &gta_path)
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn check_cef_installed(gta_path: String) -> bool {
    installation::InstallationManager::check_cef_installed(&gta_path)
}

#[tauri::command]
pub async fn download_cef_bundle(
    url: String,
    gta_path: String,
    force: Option<bool>,
) -> std::result::Result<(), String> {
    let manager = installation::InstallationManager::new();
    manager
        .download_cef_bundle(&url, &gta_path, force.unwrap_or(false))
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn verify_cef_bundle(url: String, gta_path: String) -> std::result::Result<Vec<String>, String> {
    let manager = installation::InstallationManager::new();
    manager
        .verify_cef_bundle(&url, &gta_path)
        .await
        .map_err(|e| e.to_string())
}

/// True while gta_sa.exe runs: its files are locked and cannot be repaired.
#[tauri::command]
pub fn is_gta_running() -> bool {
    let mut system = sysinfo::System::new();
    system.refresh_processes();
    let running = system
        .processes()
        .values()
        .any(|p| p.name().eq_ignore_ascii_case("gta_sa.exe"));
    running
}

#[tauri::command]
pub fn deploy_samp_runtime(gta_path: String) -> std::result::Result<(), String> {
    warzone_client::deploy_d3dx9(&gta_path).map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn install_sa_essentials(
    window: tauri::Window,
    url: String,
    gta_path: String,
) -> std::result::Result<(), String> {
    let manager = installation::InstallationManager::new();
    manager
        .install_sa_essentials(&url, &gta_path, |downloaded, total| {
            let _ = window.emit(
                "essentials-download-progress",
                GtaDownloadProgress { downloaded, total },
            );
        })
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn check_mods_updates(mods_url: String, gta_path: String) -> std::result::Result<Vec<String>, String> {
    let manager = installation::InstallationManager::new();
    manager
        .check_mods_updates(&mods_url, &gta_path)
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn download_mods_update(
    mods_url: String,
    files: Vec<String>,
    gta_path: String,
) -> std::result::Result<(), String> {
    let manager = installation::InstallationManager::new();
    manager
        .download_mods_update(&mods_url, files, &gta_path)
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn list_suggested_mods(
    mods_url: String,
    gta_path: String,
) -> std::result::Result<Vec<installation::SuggestedModInfo>, String> {
    let manager = installation::InstallationManager::new();
    manager
        .list_suggested_mods(&mods_url, &gta_path)
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn install_suggested_mod(
    mods_url: String,
    files: Vec<String>,
    gta_path: String,
) -> std::result::Result<(), String> {
    let manager = installation::InstallationManager::new();
    manager
        .install_suggested_mod(&mods_url, files, &gta_path)
        .await
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn remove_suggested_files(
    files: Vec<String>,
    gta_path: String,
) -> std::result::Result<(), String> {
    installation::InstallationManager::remove_suggested_files(files, &gta_path)
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn scan_script_whitelist(
    gta_path: String,
) -> std::result::Result<script_whitelist::ScriptScanResult, String> {
    let manifest = script_whitelist::ScriptWhitelistManifest::load()
        .map_err(|e| e.to_string())?;

    Ok(script_whitelist::scan_gta_scripts(&gta_path, &manifest))
}

// Auto-connect command for WARZONE server
#[tauri::command]
pub fn ensure_warzone_assets() -> std::result::Result<String, String> {
    let splash = warzone_client::ensure_warzone_client_assets().map_err(|e| e.to_string())?;
    Ok(splash.to_string_lossy().into_owned())
}

#[tauri::command]
pub async fn connect_to_warzone_server(
    _app: tauri::AppHandle,
    name: String,
    gta_path: String,
    dll_path: String,
    omp_file: String,
) -> std::result::Result<(), String> {
    let config = config::LauncherConfig::load()
        .map_err(|e| format!("Failed to load config: {}", e))?;

    // gta_path should be the directory, not the full path to exe
    let gta_dir = std::path::Path::new(&gta_path)
        .parent()
        .ok_or_else(|| "Invalid GTA path".to_string())?
        .to_str()
        .ok_or_else(|| "Invalid GTA path encoding".to_string())?
        .to_string();

    // Verify files exist
    if !std::path::Path::new(&gta_path).exists() {
        return Err(format!("GTA executable not found: {}", gta_path));
    }
    if !std::path::Path::new(&dll_path).exists() {
        return Err(format!("samp.dll not found: {}", dll_path));
    }
    warzone_client::deploy_d3dx9(&gta_dir).map_err(|e| format!("DirectX: {}", e))?;
    let splash_path = warzone_client::ensure_warzone_client_assets()
        .map_err(|e| format!("Warzone client assets: {}", e))?;

    let omp_path = warzone_client::resolve_omp_client_for_inject(&gta_dir, &omp_file)
        .map_err(|e| format!("open.mp client: {}", e))?
        .to_string_lossy()
        .into_owned();

    let splash = splash_path.to_string_lossy().into_owned();

    match injector::run_samp(
        &name,
        &config.server.ip,
        config.server.port as i32,
        &gta_dir,
        &dll_path,
        &omp_path,
        &splash,
        "",
        "",
    )
    .await
    {
        Ok(_pid) => Ok(()),
        Err(e) => {
            log::warn!("{}", e);
            match e {
                LauncherError::AccessDenied(_) => Err("need_admin".to_string()),
                _ => Err(format!("Failed to start game: {}", e)),
            }
        }
    }
}

#[tauri::command]
pub fn get_launcher_config() -> std::result::Result<config::LauncherConfig, String> {
    config::LauncherConfig::load().map_err(|e| e.to_string())
}

#[tauri::command]
pub fn save_launcher_config(config: config::LauncherConfig) -> std::result::Result<(), String> {
    config.save().map_err(|e| e.to_string())
}

#[derive(Clone, serde::Serialize)]
pub struct RemoteConfigStatus {
    /// true when the remote file was downloaded on this call.
    fresh: bool,
    min_launcher_version: Option<String>,
    error: Option<String>,
}

/// Downloads the remote config into the local cache. Never fails: when the
/// network is down the last cached copy (if any) keeps being used.
#[tauri::command]
pub async fn refresh_remote_config() -> RemoteConfigStatus {
    match config::RemoteConfig::fetch_and_cache().await {
        Ok(remote) => RemoteConfigStatus {
            fresh: true,
            min_launcher_version: remote.min_launcher_version,
            error: None,
        },
        Err(e) => {
            warn!("[config] remote config unavailable, using cache: {}", e);
            let cached = config::RemoteConfig::load_cached().unwrap_or_default();
            RemoteConfigStatus {
                fresh: false,
                min_launcher_version: cached.min_launcher_version,
                error: Some(e.to_string()),
            }
        }
    }
}
