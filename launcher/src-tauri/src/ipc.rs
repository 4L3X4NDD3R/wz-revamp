use once_cell::sync::Lazy;
use std::collections::{HashMap, HashSet};
use std::io::BufRead;
use std::net::{TcpListener, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;
use tauri::{AppHandle, Manager, PhysicalPosition, PhysicalSize, WindowBuilder, WindowUrl};

use crate::constants::*;
use crate::overlay_win;

type SharedStreams = Arc<Mutex<HashMap<i32, TcpStream>>>;

pub static GAME_STREAMS: Lazy<SharedStreams> = Lazy::new(|| Arc::new(Mutex::new(HashMap::new())));

/// Fallback if omp-client never sends hide_overlay.
const IN_GAME_SPLASH_SAFETY_SECS: u64 = 10;

static IN_GAME_HIDE_TIMERS: Lazy<Mutex<HashMap<i32, Arc<AtomicBool>>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));

static IN_GAME_HIDE_STARTED: Lazy<Mutex<HashSet<i32>>> = Lazy::new(|| Mutex::new(HashSet::new()));

fn warzone_splash_label(pid: i32) -> String {
    format!("warzone_splash:{}", pid)
}

fn omp_overlay_label(pid: i32) -> String {
    format!("omp_overlay_window:{}", pid)
}

/// Legacy Tauri splash window (unused; in-game splash is warzone-client.dll). Closes the
/// window if it still exists so dismiss/hide IPC stays safe.
pub fn dismiss_warzone_splash(app: &AppHandle, pid: i32) {
    let label = warzone_splash_label(pid);
    if let Some(window) = app.get_window(&label) {
        let _ = window.hide();
        let _ = window.close();
        log::info!("warzone splash window closed for pid {}", pid);
    }
}

fn suppress_omp_overlay(app: &AppHandle, pid: i32) {
    let label = omp_overlay_label(pid);
    if let Some(win) = app.get_window(&label) {
        overlay_win::hide_omp_stub(&win);
        let _ = win.close();
    }
}

fn ensure_omp_stub_hidden(app: &AppHandle, pid: i32) {
    let label = omp_overlay_label(pid);
    if let Some(win) = app.get_window(&label) {
        overlay_win::hide_omp_stub(&win);
    }
}

fn spawn_omp_stub_guard(app: AppHandle, pid: i32) {
    thread::spawn(move || {
        for _ in 0..240 {
            ensure_omp_stub_hidden(&app, pid);
            thread::sleep(Duration::from_millis(50));
        }
    });
}

/// OMP loading overlay window must exist so omp-client can send hide_overlay when done.
pub fn show_game_overlay(app: &AppHandle, pid: i32) {
    show_game_overlay_inner(app, pid);
}

fn show_game_overlay_inner(app: &AppHandle, pid: i32) {
    let label = omp_overlay_label(pid);
    if app.get_window(&label).is_some() {
        ensure_omp_stub_hidden(app, pid);
        return;
    }

    match WindowBuilder::new(
        app,
        &label,
        WindowUrl::App(format!("index.html?attached_id={}&omp_stub=1", pid).into()),
    )
    .transparent(true)
    .decorations(false)
    .always_on_top(false)
    .resizable(false)
    .visible(false)
    .skip_taskbar(true)
    .build()
    {
        Ok(window) => {
            let _ = window.set_title(&label);
            let _ = window.set_size(PhysicalSize::new(1u32, 1u32));
            let _ = window.set_position(PhysicalPosition::new(-32000i32, -32000i32));
            overlay_win::hide_omp_stub(&window);
            spawn_omp_stub_guard(app.clone(), pid);
        }
        Err(err) => {
            log::error!("failed to create omp overlay window: {}", err);
        }
    }
}

pub fn position_game_overlay(app: &AppHandle, pid: i32, _x: i32, _y: i32, _w: i32, _h: i32) {
    ensure_omp_stub_hidden(app, pid);
}

pub fn hide_game_overlay(app: &AppHandle, pid: i32) {
    cancel_in_game_splash_hide_timer(pid);
    match crate::warzone_client::signal_in_game_splash_hide() {
        Ok(()) => log::info!("warzone splash hide signal for pid {} (hide_overlay)", pid),
        Err(e) => log::warn!("warzone splash hide signal failed for pid {}: {}", pid, e),
    }
    dismiss_warzone_splash(app, pid);
    suppress_omp_overlay(app, pid);
}

fn schedule_in_game_splash_hide(pid: i32) {
    {
        let mut started = IN_GAME_HIDE_STARTED.lock().unwrap();
        if !started.insert(pid) {
            return;
        }
    }

    let cancelled = Arc::new(AtomicBool::new(false));
    IN_GAME_HIDE_TIMERS
        .lock()
        .unwrap()
        .insert(pid, cancelled.clone());
    thread::spawn(move || {
        thread::sleep(Duration::from_secs(IN_GAME_SPLASH_SAFETY_SECS));
        if cancelled.swap(true, Ordering::SeqCst) {
            IN_GAME_HIDE_STARTED.lock().unwrap().remove(&pid);
            return;
        }
        IN_GAME_HIDE_TIMERS.lock().unwrap().remove(&pid);
        IN_GAME_HIDE_STARTED.lock().unwrap().remove(&pid);
        match crate::warzone_client::signal_in_game_splash_hide() {
            Ok(()) => log::info!(
                "warzone in-game splash safety hide for pid {} ({}s)",
                pid,
                IN_GAME_SPLASH_SAFETY_SECS
            ),
            Err(e) => log::warn!("warzone splash safety hide failed for pid {}: {}", pid, e),
        }
    });
}

fn cancel_in_game_splash_hide_timer(pid: i32) {
    if let Some(flag) = IN_GAME_HIDE_TIMERS.lock().unwrap().get(&pid) {
        flag.store(true, Ordering::SeqCst);
    }
    IN_GAME_HIDE_TIMERS.lock().unwrap().remove(&pid);
    IN_GAME_HIDE_STARTED.lock().unwrap().remove(&pid);
}

pub fn listen_for_ipc(app_handle: AppHandle) {
    thread::spawn(move || {
        let listener = match TcpListener::bind(format!("127.0.0.1:{}", IPC_PORT)) {
            Ok(l) => l,
            Err(e) => {
                log::error!("Failed to bind to IPC port: {}", e);
                return;
            }
        };

        for stream in listener.incoming() {
            if let Ok(stream) = stream {
                let handle = app_handle.clone();
                let mut tracked_pids: HashSet<i32> = HashSet::new();

                thread::spawn(move || {
                    let Ok(stream_clone) = stream.try_clone() else {
                        log::error!("Failed to clone IPC stream");
                        return;
                    };
                    let mut reader = std::io::BufReader::new(stream_clone);
                    let mut line = String::new();
                    while let Ok(bytes) = reader.read_line(&mut line) {
                        if bytes == 0 {
                            for pid in tracked_pids.iter() {
                                hide_game_overlay(&handle, *pid);
                            }
                            break;
                        }

                        if line.starts_with("init:") {
                            if let Some(pid_str) = line.strip_prefix("init:") {
                                if let Ok(pid) = pid_str.trim().parse::<i32>() {
                                    tracked_pids.insert(pid);
                                    schedule_in_game_splash_hide(pid);
                                    show_game_overlay_inner(&handle, pid);
                                    if let Ok(stream_clone) = stream.try_clone() {
                                        if let Ok(mut streams) = GAME_STREAMS.lock() {
                                            streams.insert(pid, stream_clone);
                                        }
                                    }
                                }
                            }
                        } else if line.starts_with("pos:") {
                            if let Some(coords) = line.strip_prefix("pos:") {
                                let parts: Vec<_> = coords.trim().split(',').collect();
                                if parts.len() == 5 {
                                    if let (Ok(_x), Ok(_y), Ok(_w), Ok(_h), Ok(pid)) = (
                                        parts[0].parse::<i32>(),
                                        parts[1].parse::<i32>(),
                                        parts[2].parse::<i32>(),
                                        parts[3].parse::<i32>(),
                                        parts[4].parse::<i32>(),
                                    ) {
                                        position_game_overlay(&handle, pid, 0, 0, 0, 0);
                                    }
                                }
                            }
                        } else if line.starts_with("show_overlay:") {
                            let parts: Vec<_> = line.trim().split(':').collect();
                            if parts.len() >= 2 {
                                if let Ok(pid) = parts[1].parse::<i32>() {
                                    schedule_in_game_splash_hide(pid);
                                    show_game_overlay(&handle, pid);
                                }
                            }
                        } else if line.starts_with("hide_overlay:") {
                            let parts: Vec<_> = line.trim().split(':').collect();
                            if parts.len() >= 2 {
                                if let Ok(pid) = parts[1].parse::<i32>() {
                                    hide_game_overlay(&handle, pid);
                                }
                            }
                        } else {
                            log::warn!("Unknown IPC command received: {}", line.trim());
                        }
                        line.clear();
                    }
                });
            }
        }
    });
}

#[tauri::command]
pub fn dismiss_warzone_splash_command(app: tauri::AppHandle, pid: i32) -> Result<(), String> {
    let _ = crate::warzone_client::signal_in_game_splash_hide();
    dismiss_warzone_splash(&app, pid);
    Ok(())
}

#[tauri::command]
pub fn send_message_to_game(id: i32, message: &str) -> std::result::Result<(), String> {
    use std::io::Write;

    let mut streams = GAME_STREAMS.lock().map_err(|_| {
        crate::errors::LauncherError::InternalError("Failed to acquire stream lock".to_string())
            .to_string()
    })?;

    if let Some(stream) = streams.get_mut(&id) {
        let full_message = format!("{}\n", message);
        stream.write_all(full_message.as_bytes()).map_err(|e| {
            crate::errors::LauncherError::Network(format!("Failed to write to stream: {}", e))
                .to_string()
        })?;
        return Ok(());
    }

    log::warn!("No IPC stream found for process ID: {}", id);
    Err(crate::errors::LauncherError::NotFound("no_stream_found".to_string()).to_string())
}
