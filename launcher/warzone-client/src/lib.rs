//! Warzone client, shipped as `warzone.asi` in the GTA folder and loaded by the
//! game's ASI loader (vorbisFile.dll). When the game was started by Warzone
//! Launcher it loads SA-MP (samp.dll, then omp-client.dll) and draws the
//! splash over the game via a Direct3D9 Present hook. Started any other way it
//! does nothing, so singleplayer keeps working.
//!
//! The launcher no longer injects anything into gta_sa.exe: it only spawns the
//! game with the SA-MP command line and these environment variables:
//!   WZ_SAMP_DLL   full path to samp.dll (required, gates everything)
//!   WZ_OMP_DLL    full path to omp-client.dll (optional)
//!   WARZONE_SPLASH_PATH, WZ_NET_ENABLE  (unchanged)

mod audio;
mod chat_forward;
mod client_cmd;
mod d3d9;
mod flight_hud;
mod log;
mod net;
mod parachute;
mod splash;
mod text;
mod hud_native;
mod input_fix;
mod samp_ac;
mod ui;
mod vehicle_alias;
mod vehicle_handling;
mod vehicles;
mod weapon_icons;
mod weapon_stats;
mod weapon_switch;
mod weapons;

/// Launcher data folder under %LOCALAPPDATA%. Must match DATA_DIR_NAME in the launcher.
pub(crate) const LAUNCHER_DATA_DIR: &str = "com.warzone.launcher";

use std::ffi::c_void;
use std::os::windows::ffi::OsStrExt;
use std::thread;
use std::time::Duration;
use windows::core::PCWSTR;
use windows::Win32::System::LibraryLoader::LoadLibraryW;
use windows::Win32::Foundation::{BOOL, HINSTANCE, TRUE};
use windows::Win32::System::SystemServices::{DLL_PROCESS_ATTACH, DLL_PROCESS_DETACH};

#[no_mangle]
#[allow(non_snake_case)]
pub unsafe extern "system" fn DllMain(
    _module: HINSTANCE,
    reason: u32,
    _reserved: *mut c_void,
) -> BOOL {
    match reason {
        DLL_PROCESS_ATTACH => {
            let Some(samp) = env_path("WZ_SAMP_DLL") else {
                // Not started by Warzone Launcher (or an old launcher that still
                // injects): stay inert.
                return TRUE;
            };

            // samp.dll is loaded synchronously here, inside the ASI loader and
            // before the game reaches WinMain. Known trade-off (measured nov
            // 2026): this is the only timing where the mouse pointer works in
            // CEF screens (loading it later from a thread, at 100 ms, 250 ms or
            // at gGameState 2, leaves the pointer hidden). But with this timing
            // SA-MP 0.3.DL hangs at "water.dat" if modloader replaces any
            // vehicle. Pending: find what SA-MP needs early for the pointer.
            if load_library(&samp) {
                log::write(&format!("asi: loaded {}", samp));
            } else {
                log::write(&format!("asi: failed to load {}", samp));
                return TRUE;
            }

            let omp = env_path("WZ_OMP_DLL");
            thread::spawn(move || {
                if let Some(omp) = omp {
                    // Same gap the injector used between samp.dll and omp-client.
                    thread::sleep(Duration::from_millis(600));
                    if load_library(&omp) {
                        log::write(&format!("asi: loaded {}", omp));
                    } else {
                        log::write(&format!("asi: failed to load {}", omp));
                    }
                }
            });

            thread::spawn(|| {
                if splash::has_splash_image() {
                    log::write("splash: embedded image ready");
                    d3d9::run();
                } else {
                    log::write("splash: no image available");
                }
            });
        }
        DLL_PROCESS_DETACH => {}
        _ => {}
    }
    TRUE
}

fn env_path(name: &str) -> Option<String> {
    std::env::var(name).ok().filter(|v| !v.trim().is_empty())
}

fn load_library(path: &str) -> bool {
    let wide: Vec<u16> = std::ffi::OsStr::new(path)
        .encode_wide()
        .chain(std::iter::once(0))
        .collect();
    unsafe { LoadLibraryW(PCWSTR(wide.as_ptr())).is_ok() }
}
