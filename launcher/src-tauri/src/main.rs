// Prevents additional console window on Windows in release, DO NOT REMOVE!!
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod cli;
mod commands;
mod config;
mod constants;
mod errors;
mod helpers;
mod injector;
mod installation;
mod overlay_win;
mod ipc;
mod query;
mod samp;
mod script_whitelist;
mod validation;
mod warzone_client;

#[path = "deeplink/lib.rs"]
#[cfg(target_os = "windows")]
mod deeplink;

use std::env;
use std::process::exit;
use std::sync::Mutex;

use cli::CliArgs;
use constants::*;
use errors::{LauncherError, Result};
use gumdrop::Options;
use injector::run_samp;
use log::{error, info, LevelFilter};
use std::fs;
use tauri::api::path::app_data_dir;
use tauri::Manager;
use tauri::PhysicalSize;

static URI_SCHEME_VALUE: Mutex<String> = Mutex::new(String::new());
static NO_OMP_FLAG: Mutex<bool> = Mutex::new(false);

#[tauri::command]
async fn get_uri_scheme_value() -> String {
    URI_SCHEME_VALUE.lock().unwrap().clone()
}

// Panic handler to prevent crashes and log errors instead
use std::panic;

#[tokio::main]
async fn main() {
    // Set up panic handler to log instead of crashing
    panic::set_hook(Box::new(|panic_info| {
        let message = if let Some(s) = panic_info.payload().downcast_ref::<&str>() {
            format!("Panic occurred: {}", s)
        } else if let Some(s) = panic_info.payload().downcast_ref::<String>() {
            format!("Panic occurred: {}", s)
        } else {
            "Panic occurred: unknown reason".to_string()
        };

        let location = if let Some(location) = panic_info.location() {
            format!(" at {}:{}:{}", location.file(), location.line(), location.column())
        } else {
            " (unknown location)".to_string()
        };

        // Log to stderr (visible in terminal)
        eprintln!("PANIC: {}{}", message, location);
        
        // Log using the logging system
        error!("{}{}", message, location);
        
        // Try to log to file as well
        if let Ok(mut file) = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open("panic.log")
        {
            use std::io::Write;
            let timestamp = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_secs();
            let _ = writeln!(file, "[{}] {}{}", timestamp, message, location);
        }
        
        // Also try to log to the main log file
        if let Ok(mut file) = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(LOG_FILE_NAME)
        {
            use std::io::Write;
            let timestamp = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_secs();
            let _ = writeln!(file, "[{}] PANIC: {}{}", timestamp, message, location);
        }
    }));

    #[cfg(windows)]
    {
        deeplink::prepare(DEEPLINK_IDENTIFIER);
    }

    if let Err(e) = simple_logging::log_to_file(LOG_FILE_NAME, LevelFilter::Info) {
        eprintln!("Failed to initialize logging: {}", e);
        exit(1);
    }

    // No AttachConsole/FreeConsole in release builds: console juggling in a GUI
    // process is one of the signals behind Defender's DefenseEvasion!ml flag.
    if let Err(e) = handle_cli_args().await {
        error!("CLI error: {}", e);
        exit(1);
    }

    if let Err(e) = run_tauri_app().await {
        error!("Failed to run Tauri app: {}", e);
        exit(1);
    }
}

async fn handle_cli_args() -> Result<()> {
    let raw_args: Vec<String> = env::args().collect();
    let parse_result = CliArgs::parse_args_default::<String>(&raw_args[1..]);

    match parse_result {
        Ok(args) => {
            args.validate()?;

            if args.no_omp {
                if let Ok(mut flag) = NO_OMP_FLAG.lock() {
                    *flag = true;
                }
            }

            if args.help {
                CliArgs::print_help_and_exit(&raw_args[0]);
            }

            if args.has_game_launch_args() {
                let gamepath = args.gamepath.as_ref().unwrap();
                let password = args.get_password();

                let omp_client_path = format!(
                    "{}/{}/omp/{}",
                    dirs_next::data_local_dir()
                        .ok_or(LauncherError::InternalError(
                            "Failed to get data directory".to_string()
                        ))?
                        .to_str()
                        .ok_or(LauncherError::InternalError(
                            "Invalid data directory path".to_string()
                        ))?,
                    DATA_DIR_NAME,
                    OMP_CLIENT_DLL
                );

                let omp_path = if args.no_omp {
                    ""
                } else {
                    &omp_client_path
                };

                run_samp(
                    args.name.as_ref().unwrap(),
                    args.host.as_ref().unwrap(),
                    args.port.unwrap(),
                    gamepath,
                    &format!("{}/{}", gamepath, SAMP_DLL),
                    omp_path,
                    "",
                    &password,
                    "",
                )
                .await
                .map_err(|e| LauncherError::InternalError(e.to_string()))?;

                info!("Successfully launched game from command line");
                exit(0);
            }
        }
        Err(e) => {
            if raw_args.len() > 1
                && (raw_args[1].contains("omp://") || raw_args[1].contains("samp://"))
            {
                if let Ok(mut uri_scheme_value) = URI_SCHEME_VALUE.lock() {
                    *uri_scheme_value = raw_args[1].clone();
                }
            } else {
                info!("Invalid CLI arguments: {}", e);
            }
        }
    }

    Ok(())
}

async fn run_tauri_app() -> Result<()> {
    let builder_result = tauri::Builder::default()
        .plugin(tauri_plugin_upload::init())
        .setup(setup_tauri_app)
        .invoke_handler(tauri::generate_handler![
            get_uri_scheme_value,
            commands::inject,
            commands::get_gtasa_path_from_samp,
            commands::get_nickname_from_samp,
            commands::get_samp_favorite_list,
            commands::rerun_as_admin,
            commands::resolve_hostname,
            commands::is_process_alive,
            commands::log_info,
            commands::log_warn,
            commands::log_error,
            commands::get_checksum_of_files,
            commands::extract_7z,
            commands::copy_files_to_gtasa,
            commands::check_gta_installed,
            commands::is_warzone_gta_install,
            commands::mark_warzone_gta_install,
            commands::find_gta_sa_root,
            commands::flatten_gta_wrapper,
            commands::select_installation_folder,
            commands::download_gta_rar,
            commands::extract_gta_rar,
            commands::check_omp_installed,
            commands::download_omp_client,
            commands::check_cef_installed,
            commands::download_cef_bundle,
            commands::verify_cef_bundle,
            commands::is_gta_running,
            commands::install_sa_essentials,
            commands::deploy_samp_runtime,
            commands::check_mods_updates,
            commands::download_mods_update,
            commands::list_suggested_mods,
            commands::install_suggested_mod,
            commands::remove_suggested_files,
            commands::scan_script_whitelist,
            commands::ensure_warzone_assets,
            commands::connect_to_warzone_server,
            commands::get_launcher_config,
            commands::save_launcher_config,
            commands::refresh_remote_config,
            query::query_server,
            ipc::send_message_to_game,
            ipc::dismiss_warzone_splash_command
        ])
        .run(tauri::generate_context!());

    match builder_result {
        Ok(_) => Ok(()),
        Err(e) => Err(LauncherError::InternalError(format!(
            "Tauri initialization failed: {}",
            e
        ))),
    }
}

fn setup_tauri_app(app: &mut tauri::App) -> std::result::Result<(), Box<dyn std::error::Error>> {
    let handle = app.handle();

    if let Some(main_window) = app.get_window("main") {
        main_window.set_min_size(Some(PhysicalSize::new(WINDOW_MIN_WIDTH, WINDOW_MIN_HEIGHT)))?;
    }

    let config = handle.config();
    if let Some(path) = app_data_dir(&config) {
        fs::create_dir_all(&path).map_err(|e| {
            error!("Failed to create app data directory: {}", e);
            e
        })?;
        // warzone-client.dll is deployed only when the player presses JUGAR
        // (connect_to_warzone_server). Dropping a DLL into AppData at startup and
        // injecting it later is what Defender's ML flags as DefenseEvasion.
    }

    #[cfg(windows)]
    setup_single_instance(handle.clone())?;

    ipc::listen_for_ipc(handle);
    Ok(())
}

/// A second launch only asks this instance to come to the front.
/// The launcher no longer registers omp:// / samp:// (Warzone never used them,
/// and taking them over from the official open.mp launcher looks hostile).
#[cfg(windows)]
fn setup_single_instance(
    handle: tauri::AppHandle,
) -> std::result::Result<(), Box<dyn std::error::Error>> {
    deeplink::listen(move |_request| {
        if let Some(window) = handle.get_window("main") {
            let _ = window.unminimize();
            let _ = window.show();
            let _ = window.set_focus();
        }
    })?;
    Ok(())
}
