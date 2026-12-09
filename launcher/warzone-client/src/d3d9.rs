//! In-game splash via Direct3D9 Present hook (same mechanism open.mp uses).
//! Draws a full-screen textured quad onto the backbuffer so it covers the game
//! even in exclusive fullscreen, where a layered Win32 window cannot.

use crate::audio;
use crate::log;
use crate::net;
use crate::splash;
use crate::text;
use minhook::MinHook;
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering};
use std::thread;
use std::time::Duration;

use windows::core::Interface;
use windows::Win32::Foundation::{HANDLE, HWND, RECT};
use windows::Win32::Graphics::Direct3D9::{
    Direct3DCreate9, IDirect3DDevice9, IDirect3DTexture9,
    D3DADAPTER_DEFAULT, D3DCREATE_FPU_PRESERVE, D3DCREATE_NOWINDOWCHANGES,
    D3DCREATE_SOFTWARE_VERTEXPROCESSING, D3DDEVICE_CREATION_PARAMETERS, D3DDEVTYPE_HAL,
    D3DFMT_A8R8G8B8, D3DFMT_UNKNOWN, D3DLOCKED_RECT, D3DPOOL_MANAGED, D3DPRESENT_PARAMETERS,
    D3DPT_TRIANGLESTRIP, D3DRS_ALPHABLENDENABLE, D3DRS_ALPHATESTENABLE, D3DRS_CULLMODE,
    D3DRS_FOGENABLE, D3DRS_LIGHTING, D3DRS_SCISSORTESTENABLE, D3DRS_SRCBLEND, D3DRS_DESTBLEND,
    D3DRS_SRGBWRITEENABLE, D3DRS_STENCILENABLE, D3DRS_ZENABLE, D3DRS_ZWRITEENABLE,
    D3DRS_TEXTUREFACTOR, D3DSAMP_ADDRESSU, D3DSAMP_ADDRESSV, D3DSAMP_MAGFILTER, D3DSAMP_MINFILTER,
    D3DSBT_ALL, D3DSWAPEFFECT_DISCARD, D3DTSS_ALPHAARG1, D3DTSS_ALPHAARG2, D3DTSS_ALPHAOP,
    D3DTSS_COLORARG1, D3DTSS_COLORARG2, D3DTSS_COLOROP, D3DVIEWPORT9, D3D_SDK_VERSION,
};
use windows::Win32::UI::WindowsAndMessaging::{GetDesktopWindow, GetWindowTextW};

const BUILD_ID: &str = "20260725-handshake-reconnect";

/// Diagnostic: if a `no_hook` marker file exists in the launcher data dir, skip
/// installing the Present hook entirely so the client cannot interfere with the
/// CEF (omp-cef) D3D9 render chain. Used to isolate white-screen issues.
fn no_hook_marker_present() -> bool {
    if let Ok(local) = std::env::var("LOCALAPPDATA") {
        for subdir in [crate::LAUNCHER_DATA_DIR] {
            let flag = std::path::PathBuf::from(&local)
                .join(subdir)
                .join("warzone")
                .join("no_hook");
            if flag.is_file() {
                return true;
            }
        }
    }
    false
}

/// IDirect3DDevice9 vtable index for Present.
const PRESENT_VTABLE_INDEX: usize = 17;

const D3DFVF_XYZRHW: u32 = 0x004;
const D3DFVF_TEX1: u32 = 0x100;
const D3DFVF_DIFFUSE: u32 = 0x040;
const OVERLAY_FVF: u32 = D3DFVF_XYZRHW | D3DFVF_TEX1;
const BAR_FVF: u32 = D3DFVF_XYZRHW | D3DFVF_DIFFUSE;

// D3DCOLOR is 0xAARRGGBB. Night-vision phosphor green: bright fill, faint remainder.
const BAR_TRACK_COLOR: u32 = 0x387CE0A0;
const BAR_FILL_COLOR: u32 = 0xFF7CE0A0;

// --- CRT look (sober). Set either flag to false to disable. ---
const CRT_FLICKER: bool = true;
const CRT_SCANLINES: bool = true;
const CRT_POWERON: bool = true;
const CRT_BREATHE: bool = true;
const CRT_STATUS_TEXT: bool = true;
/// Vertical period of the scanline pattern in pixels (one dark line every N px).
const SCANLINE_PERIOD: u32 = 4;
/// Darkness of each scanline (alpha of the black line, 0..255).
const SCANLINE_ALPHA: u8 = 0x24;
/// CRT power-on vertical expand duration (ms).
const POWERON_MS: u64 = 320;
/// Slow breathing zoom amplitude (fraction) and period (seconds).
const BREATHE_AMPL: f32 = 0.02;
const BREATHE_PERIOD_S: f32 = 8.0;

// Fixed-function texture op constants.
const D3DTOP_SELECTARG1: u32 = 2;
const D3DTOP_MODULATE: u32 = 4;
const D3DTA_TEXTURE: u32 = 2;
const D3DTA_TFACTOR: u32 = 3;

type PresentFn =
    unsafe extern "system" fn(*mut c_void, *const RECT, *const RECT, HWND, *const c_void) -> i32;

static RUNNING: AtomicBool = AtomicBool::new(false);
static HOOK_INSTALLED: AtomicBool = AtomicBool::new(false);
static HOOK_RELEASED: AtomicBool = AtomicBool::new(false);
static ORIG_PRESENT: AtomicUsize = AtomicUsize::new(0);
static PRESENT_TARGET: AtomicUsize = AtomicUsize::new(0);

static TEX_PTR: AtomicUsize = AtomicUsize::new(0);
static TEX_DEVICE: AtomicUsize = AtomicUsize::new(0);
static TEX_W: AtomicU32 = AtomicU32::new(0);
static TEX_H: AtomicU32 = AtomicU32::new(0);

static SCAN_TEX_PTR: AtomicUsize = AtomicUsize::new(0);
static SCAN_TEX_DEVICE: AtomicUsize = AtomicUsize::new(0);
static FIRST_FRAME_MS: AtomicU64 = AtomicU64::new(0);

static TXT_TEX_PTR: AtomicUsize = AtomicUsize::new(0);
static TXT_TEX_DEVICE: AtomicUsize = AtomicUsize::new(0);
static TXT_W: AtomicU32 = AtomicU32::new(0);
static TXT_H: AtomicU32 = AtomicU32::new(0);
static TXT_HASH: AtomicU64 = AtomicU64::new(0);

static LOG_PRESENT: AtomicBool = AtomicBool::new(false);
static LOG_SUPPRESSED: AtomicBool = AtomicBool::new(false);
static LOG_DRAW: AtomicBool = AtomicBool::new(false);
static LOG_VIEWPORT_FAIL: AtomicBool = AtomicBool::new(false);
static LOG_TEX_FAIL: AtomicBool = AtomicBool::new(false);
static LOG_SB_FAIL: AtomicBool = AtomicBool::new(false);
static LOG_BEGIN_FAIL: AtomicBool = AtomicBool::new(false);

fn log_once(flag: &AtomicBool, msg: &str) {
    if !flag.swap(true, Ordering::SeqCst) {
        log::write(msg);
    }
}

fn overlay_draw_disabled() -> bool {
    static DISABLED: once_cell::sync::OnceCell<bool> = once_cell::sync::OnceCell::new();
    *DISABLED.get_or_init(|| {
        std::env::var("WZ_OVERLAY_DISABLE")
            .map(|v| v == "1" || v.eq_ignore_ascii_case("true"))
            .unwrap_or(false)
    })
}

/// Re-arm RPC 223 after a SA-MP reconnect (server restart with GTA still open).
/// The Present hook stays installed (passive); we only clear the "released" latch
/// so release_present_hook_if_idle can send cef-ready again once auth is done.
pub fn arm_cef_ready_resend() {
    HOOK_RELEASED.store(false, Ordering::SeqCst);
    log::write("overlay: cef-ready re-armed for reconnect");
}

/// Release Present hook after auth. We must notify the server (RPC 223) *before*
/// removing the hook, and only remove it once that RPC actually went out. If we
/// unhooked first and the RPC failed (not connected yet), the hook would be gone
/// and we could never retry, leaving the server stuck on the slow fallback.
/// Once auth is done and the splash has faded, warzone-client must stop touching
/// D3D9 so omp-cef can render. We do NOT remove the MinHook trampoline: cef.asi
/// also hooks Present, and removing our hook would restore the original bytes and
/// corrupt cef.asi's hook chain (breaking CEF init/rendering). Instead we leave a
/// passive hook that only forwards to the original Present and draws nothing.
/// Removal can be force-enabled for experiments with WZ_CEF_UNHOOK=1.
unsafe fn release_present_hook_if_idle() {
    if HOOK_RELEASED.load(Ordering::Relaxed) || !net::idle() {
        return;
    }

    // Keep covering the game until the splash has fully faded.
    if splash::overlay_alpha().is_some() {
        return;
    }

    // Best-effort notify the server it can open omp-cef (skipped when the beacon
    // is disabled; the server then relies on its own fallback timer).
    if !net::beacon_disabled() {
        if !net::send_cef_ready_rpc() {
            return;
        }
    }

    HOOK_RELEASED.store(true, Ordering::SeqCst);

    let unhook = std::env::var("WZ_CEF_UNHOOK")
        .map(|v| v == "1" || v.eq_ignore_ascii_case("true"))
        .unwrap_or(false);

    if !unhook {
        // Passive coexistence: hook stays, draws nothing (overlay_alpha is None),
        // so cef.asi's Present hook chain is never disturbed.
        log::write("overlay: present hook now passive (cef compatibility, no unhook)");
        return;
    }

    let target = PRESENT_TARGET.load(Ordering::Relaxed);
    if target == 0 {
        return;
    }
    if let Err(e) = MinHook::disable_hook(target as *mut c_void) {
        log::write(&format!("overlay: disable_hook failed {:?}", e));
        return;
    }
    if let Err(e) = MinHook::remove_hook(target as *mut c_void) {
        log::write(&format!("overlay: remove_hook failed {:?}", e));
        return;
    }
    HOOK_INSTALLED.store(false, Ordering::SeqCst);
    log::write("overlay: present hook released (forced unhook)");
}

#[repr(C)]
#[derive(Clone, Copy)]
struct Vertex {
    x: f32,
    y: f32,
    z: f32,
    rhw: f32,
    u: f32,
    v: f32,
}

#[repr(C)]
#[derive(Clone, Copy)]
struct ColorVertex {
    x: f32,
    y: f32,
    z: f32,
    rhw: f32,
    color: u32,
}

pub fn run() {
    if RUNNING.swap(true, Ordering::SeqCst) {
        return;
    }

    log::write(&format!("overlay: warzone-client {}", BUILD_ID));

    if no_hook_marker_present() {
        log::write("overlay: no_hook marker present, skipping present hook (diagnostic)");
        return;
    }

    splash::clear_launcher_hide_flag();
    splash::preload_image();

    thread::spawn(hide_poll_loop);

    // Decode the image before hooking so the texture is ready on the very first
    // drawn frame (avoids a brief black flash where we draw with no texture yet).
    for _ in 0..200 {
        if splash::source_rgba().is_some() {
            break;
        }
        thread::sleep(Duration::from_millis(5));
    }

    // Retry: the game may not have loaded d3d9 / created its device yet.
    for attempt in 0..50 {
        if unsafe { install_present_hook() } {
            log::write("overlay: present hook installed");
            return;
        }
        if attempt == 0 {
            log::write("overlay: waiting for d3d9");
        }
        thread::sleep(Duration::from_millis(100));
    }
    log::write("overlay: failed to install present hook");
    RUNNING.store(false, Ordering::SeqCst);
}

fn hide_poll_loop() {
    loop {
        splash::sync_hide_from_disk();
        thread::sleep(Duration::from_millis(150));
    }
}

/// Create a throwaway device to read the real Present address, then trampoline-hook
/// the function itself (intercepts every caller regardless of vtable/proxy).
unsafe fn install_present_hook() -> bool {
    if HOOK_INSTALLED.load(Ordering::SeqCst) {
        return true;
    }

    let Some(d3d) = Direct3DCreate9(D3D_SDK_VERSION) else {
        return false;
    };

    let hwnd = GetDesktopWindow();
    let mut pp = D3DPRESENT_PARAMETERS::default();
    pp.Windowed = true.into();
    pp.SwapEffect = D3DSWAPEFFECT_DISCARD;
    pp.hDeviceWindow = hwnd;
    pp.BackBufferFormat = D3DFMT_UNKNOWN;

    let behavior = (D3DCREATE_SOFTWARE_VERTEXPROCESSING
        | D3DCREATE_FPU_PRESERVE
        | D3DCREATE_NOWINDOWCHANGES) as u32;

    let mut device: Option<IDirect3DDevice9> = None;
    if d3d
        .CreateDevice(
            D3DADAPTER_DEFAULT,
            D3DDEVTYPE_HAL,
            hwnd,
            behavior,
            &mut pp,
            &mut device,
        )
        .is_err()
    {
        return false;
    }
    let Some(device) = device else {
        return false;
    };

    let device_ptr = device.as_raw();
    let vtable = *(device_ptr as *const *mut usize);
    let present_addr = *vtable.add(PRESENT_VTABLE_INDEX);
    if present_addr == 0 {
        return false;
    }

    let target = present_addr as *mut c_void;
    let detour = hk_present as *const () as *mut c_void;
    let trampoline = match MinHook::create_hook(target, detour) {
        Ok(t) => t,
        Err(e) => {
            log::write(&format!("overlay: create_hook failed {:?}", e));
            return false;
        }
    };
    ORIG_PRESENT.store(trampoline as usize, Ordering::SeqCst);

    if let Err(e) = MinHook::enable_hook(target) {
        log::write(&format!("overlay: enable_hook failed {:?}", e));
        return false;
    }

    PRESENT_TARGET.store(present_addr, Ordering::SeqCst);
    HOOK_INSTALLED.store(true, Ordering::SeqCst);
    true
}

unsafe extern "system" fn hk_present(
    device_ptr: *mut c_void,
    source_rect: *const RECT,
    dest_rect: *const RECT,
    window_override: HWND,
    dirty_region: *const c_void,
) -> i32 {
    log_once(&LOG_PRESENT, "overlay: present hook firing");

    // Launcher authentication beacon. Runs on the game's main thread (Present is
    // called there) so we never touch RakNet concurrently with the game loop.
    net::tick();
    // Server-driven UI (chat hidden during login). Independent of the beacon.
    crate::ui::tick();
    crate::client_cmd::tick();
    crate::chat_forward::tick();
    // Custom weapon models: installs the AddWeaponModel hook once the server asks.
    crate::weapons::tick();
    // Per-variant weapon stats and dynamic spread for the local player.
    crate::weapon_stats::tick();
    // HUD icon of the custom variant in hand.
    crate::weapon_icons::tick();
    // Q/E through the virtual weapon slot.
    crate::weapon_switch::tick();
    // Custom vehicle models (registered once the server sends the list).
    crate::vehicles::tick();
    crate::vehicle_handling::tick();
    // Helicopters, planes and the tank: simulated as their parent model, drawn as the custom one.
    crate::vehicle_alias::tick();
    // Custom clan parachutes: hide GTA's own canopy on the peds that have one.
    crate::parachute::tick();
    // WZ HUD: GTA's own HUD off and the magazine reported to the server.
    crate::hud_native::tick();
    // Pilots: boresight W and flight path marker (traces the aim line, so before resync).
    crate::flight_hud::tick();
    crate::input_fix::tick();
    // Last: our ticks ran between samp.dll's two anti-tamper checksums of the
    // vehicle / ped pools (it wraps this Present call); accept what we wrote.
    crate::samp_ac::resync();
    // Diagnostic: log frames longer than 150 ms (suspected cause of lost input).
    {
        use std::sync::Mutex;
        use std::time::Instant;
        static LAST: Mutex<Option<Instant>> = Mutex::new(None);
        if let Ok(mut last) = LAST.lock() {
            let now = Instant::now();
            if let Some(prev) = *last {
                let ms = now.duration_since(prev).as_millis();
                if ms >= 150 {
                    log::write(&format!("frame: long frame {} ms", ms));
                }
            }
            *last = Some(now);
        }
    }

    if !overlay_draw_disabled() {
        match splash::overlay_alpha() {
            Some(alpha) => {
                let _ = try_draw(device_ptr, alpha);
            }
            None => {
                audio::stop();
                log_once(&LOG_SUPPRESSED, "overlay: present firing but want_overlay=false");
            }
        }
    }

    // Pilots' marks, once the splash is gone (draws nothing unless the server asked).
    if splash::overlay_alpha().is_none() {
        crate::flight_hud::draw(device_ptr);
    }

    let original = ORIG_PRESENT.load(Ordering::SeqCst);
    if original == 0 {
        return 0;
    }
    let present: PresentFn = std::mem::transmute(original);
    let result = present(device_ptr, source_rect, dest_rect, window_override, dirty_region);

    unsafe {
        release_present_hook_if_idle();
    }

    result
}

unsafe fn try_draw(device_ptr: *mut c_void, alpha: f32) -> Option<()> {
    let device = IDirect3DDevice9::from_raw_borrowed(&device_ptr)?;

    let mut vp = D3DVIEWPORT9::default();
    if device.GetViewport(&mut vp).is_err() || vp.Width == 0 || vp.Height == 0 {
        log_once(&LOG_VIEWPORT_FAIL, "overlay: GetViewport failed");
        return None;
    }

    note_title(device);

    let (tex_ptr, src_w, src_h) = match ensure_texture(device, device_ptr) {
        Some(t) => t,
        None => {
            log_once(&LOG_TEX_FAIL, "overlay: ensure_texture failed");
            return None;
        }
    };
    let texture = IDirect3DTexture9::from_raw_borrowed(&tex_ptr)?;

    let state = match device.CreateStateBlock(D3DSBT_ALL) {
        Ok(s) => s,
        Err(_) => {
            log_once(&LOG_SB_FAIL, "overlay: CreateStateBlock failed");
            return None;
        }
    };

    let began = device.BeginScene().is_ok();
    if !began {
        log_once(&LOG_BEGIN_FAIL, "overlay: BeginScene failed");
    }

    apply_overlay_state(device);

    let alpha = alpha.clamp(0.0, 1.0);
    let elapsed = splash::visible_elapsed_ms();
    let poweron = if CRT_POWERON { poweron_progress(elapsed) } else { 1.0 };
    let vscale = poweron_vscale(poweron);
    let zoom = if CRT_BREATHE { breathe_zoom() } else { 1.0 };

    // During power-on the picture is a thin expanding band; fill black behind it so
    // the game/OMP never shows through (matches a CRT tube switching on).
    if CRT_POWERON && poweron < 1.0 {
        let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, 2); // SELECTARG1
        let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, 0); // DIFFUSE
        let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, 2);
        let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, 0);
        let _ = device.SetFVF(BAR_FVF);
        draw_rect(device, 0.0, 0.0, vp.Width as f32, vp.Height as f32, scale_alpha(0xFF000000, alpha));
        apply_overlay_state(device);
    }

    let bright = if CRT_FLICKER { flicker_brightness() } else { 1.0 };
    let factor = texture_factor(bright, alpha);
    let _ = device.SetRenderState(D3DRS_TEXTUREFACTOR, factor);

    let _ = device.SetTexture(0, texture);
    let verts = build_quad(vp.Width, vp.Height, src_w, src_h, zoom, vscale);
    let _ = device.DrawPrimitiveUP(
        D3DPT_TRIANGLESTRIP,
        2,
        verts.as_ptr() as *const c_void,
        std::mem::size_of::<Vertex>() as u32,
    );

    if CRT_SCANLINES {
        draw_scanlines(device, device_ptr, vp.Width, vp.Height);
    }

    // CRT power-on beam: a bright line that fades as the picture expands.
    if CRT_POWERON && poweron < 1.0 {
        let beam_a = (1.0 - poweron).powi(2) * alpha;
        let beam_h = (vp.Height as f32 * 0.012).max(2.0);
        let beam_y = vp.Height as f32 * 0.5 - beam_h * 0.5;
        let color = scale_alpha(0xFFEFFFF2, beam_a);
        let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, 2);
        let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, 0);
        let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, 2);
        let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, 0);
        let _ = device.SetFVF(BAR_FVF);
        draw_rect(device, 0.0, beam_y, vp.Width as f32, beam_h, color);
    }

    // Status text + bar only after the tube has settled, faded with the overlay.
    if poweron >= 1.0 {
        if CRT_STATUS_TEXT {
            draw_status_text(device, device_ptr, vp.Width, vp.Height, alpha);
        }
        draw_progress_bar(device, vp.Width, vp.Height, splash::progress(), alpha);
    }

    if began {
        let _ = device.EndScene();
    }

    let _ = state.Apply();
    splash::mark_visible();
    audio::play_once();
    log_once(&LOG_DRAW, &format!("overlay: first draw {}x{}", vp.Width, vp.Height));
    Some(())
}

/// Subtle phosphor brightness pulse in 0.90..=1.0.
fn flicker_brightness() -> f32 {
    let t = now_secs();
    // Two detuned sines keep the pulse from feeling mechanical.
    let pulse = 0.5 + 0.5 * (t * 6.0).sin() * 0.7 + 0.3 * (t * 23.0).sin();
    (0.95 + 0.05 * pulse).clamp(0.90, 1.0)
}

/// Pack brightness (rgb) and fade (alpha) into a D3DCOLOR for TEXTUREFACTOR.
fn texture_factor(brightness: f32, alpha: f32) -> u32 {
    let v = (brightness.clamp(0.0, 1.0) * 255.0) as u32;
    let a = (alpha.clamp(0.0, 1.0) * 255.0) as u32;
    (a << 24) | (v << 16) | (v << 8) | v
}

/// 0.0 at power-on start, 1.0 once settled.
fn poweron_progress(elapsed_ms: u64) -> f32 {
    if elapsed_ms >= POWERON_MS {
        return 1.0;
    }
    elapsed_ms as f32 / POWERON_MS as f32
}

/// Vertical scale of the picture during power-on: a thin line expanding to full height.
fn poweron_vscale(progress: f32) -> f32 {
    if progress >= 1.0 {
        return 1.0;
    }
    let ease = 1.0 - (1.0 - progress).powi(3);
    0.04 + 0.96 * ease
}

/// Slow zoom-in factor for the breathing effect (>= 1.0).
fn breathe_zoom() -> f32 {
    let t = now_secs();
    let phase = (t / BREATHE_PERIOD_S) * std::f32::consts::TAU;
    1.0 + BREATHE_AMPL * (0.5 - 0.5 * phase.cos())
}

fn now_secs() -> f32 {
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0);
    let start = FIRST_FRAME_MS.load(Ordering::SeqCst);
    if start == 0 {
        FIRST_FRAME_MS.store(now, Ordering::SeqCst);
        return 0.0;
    }
    now.saturating_sub(start) as f32 / 1000.0
}

/// Tiled dark lines over the whole frame for a CRT scanline look.
unsafe fn draw_scanlines(device: &IDirect3DDevice9, device_ptr: *mut c_void, view_w: u32, view_h: u32) {
    let tex_ptr = match ensure_scanline_texture(device, device_ptr) {
        Some(p) => p,
        None => return,
    };
    let Some(tex) = IDirect3DTexture9::from_raw_borrowed(&tex_ptr) else {
        return;
    };

    let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, D3DTOP_SELECTARG1);
    let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, D3DTA_TEXTURE);
    // Modulate the line alpha by the fade-out factor so scanlines fade with the image.
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, D3DTOP_MODULATE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, D3DTA_TEXTURE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG2, D3DTA_TFACTOR);
    let _ = device.SetSamplerState(0, D3DSAMP_ADDRESSV, 1); // WRAP
    let _ = device.SetSamplerState(0, D3DSAMP_MINFILTER, 1); // POINT (crisp lines)
    let _ = device.SetSamplerState(0, D3DSAMP_MAGFILTER, 1);
    let _ = device.SetFVF(OVERLAY_FVF);
    let _ = device.SetTexture(0, tex);

    let vrep = view_h as f32 / SCANLINE_PERIOD as f32;
    let (vw, vh) = (view_w as f32, view_h as f32);
    let o = -0.5_f32;
    let verts = [
        Vertex { x: o, y: o, z: 0.0, rhw: 1.0, u: 0.0, v: 0.0 },
        Vertex { x: vw + o, y: o, z: 0.0, rhw: 1.0, u: 1.0, v: 0.0 },
        Vertex { x: o, y: vh + o, z: 0.0, rhw: 1.0, u: 0.0, v: vrep },
        Vertex { x: vw + o, y: vh + o, z: 0.0, rhw: 1.0, u: 1.0, v: vrep },
    ];
    let _ = device.DrawPrimitiveUP(
        D3DPT_TRIANGLESTRIP,
        2,
        verts.as_ptr() as *const c_void,
        std::mem::size_of::<Vertex>() as u32,
    );
}

unsafe fn apply_overlay_state(device: &IDirect3DDevice9) {
    let set = |s, v: u32| {
        let _ = device.SetRenderState(s, v);
    };
    set(D3DRS_ZENABLE, 0);
    set(D3DRS_ZWRITEENABLE, 0);
    set(D3DRS_LIGHTING, 0);
    set(D3DRS_CULLMODE, 1); // D3DCULL_NONE
    set(D3DRS_ALPHABLENDENABLE, 1);
    set(D3DRS_SRCBLEND, 5); // D3DBLEND_SRCALPHA
    set(D3DRS_DESTBLEND, 6); // D3DBLEND_INVSRCALPHA
    set(D3DRS_ALPHATESTENABLE, 0);
    set(D3DRS_FOGENABLE, 0);
    set(D3DRS_STENCILENABLE, 0);
    set(D3DRS_SCISSORTESTENABLE, 0);
    set(D3DRS_SRGBWRITEENABLE, 0);

    let _ = device.SetSamplerState(0, D3DSAMP_MINFILTER, 2); // LINEAR
    let _ = device.SetSamplerState(0, D3DSAMP_MAGFILTER, 2);
    let _ = device.SetSamplerState(0, D3DSAMP_ADDRESSU, 3); // CLAMP
    let _ = device.SetSamplerState(0, D3DSAMP_ADDRESSV, 3);

    // MODULATE texture by TEXTUREFACTOR so the flicker brightness (rgb) and the
    // fade-out (alpha) both apply; with a white opaque factor this is a no-op.
    let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, D3DTOP_MODULATE);
    let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, D3DTA_TEXTURE);
    let _ = device.SetTextureStageState(0, D3DTSS_COLORARG2, D3DTA_TFACTOR);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, D3DTOP_MODULATE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, D3DTA_TEXTURE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG2, D3DTA_TFACTOR);

    let _ = device.SetPixelShader(None);
    let _ = device.SetVertexShader(None);
    let _ = device.SetFVF(OVERLAY_FVF);
}

/// Center-crop "cover" quad in screen space (pre-transformed XYZRHW).
/// `zoom` insets the UVs for a breathing zoom-in; `vscale` shrinks the quad
/// vertically around the center for the CRT power-on expand.
fn build_quad(view_w: u32, view_h: u32, src_w: u32, src_h: u32, zoom: f32, vscale: f32) -> [Vertex; 4] {
    let (vw, vh) = (view_w as f32, view_h as f32);
    let (sw, sh) = (src_w.max(1) as f32, src_h.max(1) as f32);

    let scale = (vw / sw).max(vh / sh);
    let visible_w = (vw / scale).min(sw);
    let visible_h = (vh / scale).min(sh);

    let mut u0 = ((sw - visible_w) / 2.0) / sw;
    let mut v0 = ((sh - visible_h) / 2.0) / sh;
    let mut u1 = 1.0 - u0;
    let mut v1 = 1.0 - v0;

    // Zoom-in: inset UVs around the center by 1/zoom.
    let z = zoom.max(1.0);
    if z > 1.0 {
        let cu = (u0 + u1) * 0.5;
        let cv = (v0 + v1) * 0.5;
        let hu = (u1 - u0) * 0.5 / z;
        let hv = (v1 - v0) * 0.5 / z;
        u0 = cu - hu;
        u1 = cu + hu;
        v0 = cv - hv;
        v1 = cv + hv;
    }

    // Vertical expand from the screen center.
    let vs = vscale.clamp(0.0, 1.0);
    let cy = vh * 0.5;
    let half = cy * vs;
    let y_top = cy - half;
    let y_bot = cy + half;

    let o = -0.5_f32;
    [
        Vertex { x: o, y: y_top + o, z: 0.0, rhw: 1.0, u: u0, v: v0 },
        Vertex { x: vw + o, y: y_top + o, z: 0.0, rhw: 1.0, u: u1, v: v0 },
        Vertex { x: o, y: y_bot + o, z: 0.0, rhw: 1.0, u: u0, v: v1 },
        Vertex { x: vw + o, y: y_bot + o, z: 0.0, rhw: 1.0, u: u1, v: v1 },
    ]
}

/// Thin centered progress bar near the bottom (dark translucent track + light fill).
unsafe fn draw_progress_bar(
    device: &IDirect3DDevice9,
    view_w: u32,
    view_h: u32,
    progress: f32,
    alpha: f32,
) {
    let vw = view_w as f32;
    let vh = view_h as f32;

    let bar_w = (vw * 0.45).round();
    let bar_h = (vh * 0.0045).round().max(3.0);
    let bar_x = ((vw - bar_w) * 0.5).round();
    let bar_y = (vh * 0.95).round();

    // Texture stays bound but is ignored: COLORARG1 = DIFFUSE selects the vertex color.
    let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, 2); // SELECTARG1
    let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, 0); // DIFFUSE
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, 2);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, 0);
    let _ = device.SetFVF(BAR_FVF);

    // Faint full-width line = remaining portion to load.
    draw_rect(device, bar_x, bar_y, bar_w, bar_h, scale_alpha(BAR_TRACK_COLOR, alpha));

    // Bright NV-green fill = loaded portion.
    let fill_w = (bar_w * progress.clamp(0.0, 1.0)).round();
    if fill_w >= 1.0 {
        draw_rect(device, bar_x, bar_y, fill_w, bar_h, scale_alpha(BAR_FILL_COLOR, alpha));
    }
}

/// Multiply a D3DCOLOR's alpha channel by `factor` (for fade-out).
fn scale_alpha(color: u32, factor: f32) -> u32 {
    let a = ((color >> 24) & 0xFF) as f32 * factor.clamp(0.0, 1.0);
    (color & 0x00FF_FFFF) | ((a as u32) << 24)
}

fn str_hash(s: &str) -> u64 {
    let mut h: u64 = 0xcbf29ce484222325;
    for b in s.bytes() {
        h ^= b as u64;
        h = h.wrapping_mul(0x100000001b3);
    }
    h.max(1)
}

/// Draw the centered military status line just above the progress bar.
unsafe fn draw_status_text(
    device: &IDirect3DDevice9,
    device_ptr: *mut c_void,
    view_w: u32,
    view_h: u32,
    alpha: f32,
) {
    let text = splash::status_text();
    let px = ((view_h as f32 * 0.020) as i32).max(12);
    let (tex_ptr, tw, th) = match ensure_text_texture(device, device_ptr, text, px) {
        Some(t) => t,
        None => return,
    };
    let Some(tex) = IDirect3DTexture9::from_raw_borrowed(&tex_ptr) else {
        return;
    };

    let _ = device.SetRenderState(D3DRS_TEXTUREFACTOR, texture_factor(1.0, alpha));
    let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, D3DTOP_SELECTARG1);
    let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, D3DTA_TEXTURE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, D3DTOP_MODULATE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, D3DTA_TEXTURE);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG2, D3DTA_TFACTOR);
    let _ = device.SetSamplerState(0, D3DSAMP_MINFILTER, 2); // LINEAR
    let _ = device.SetSamplerState(0, D3DSAMP_MAGFILTER, 2);
    let _ = device.SetSamplerState(0, D3DSAMP_ADDRESSU, 3); // CLAMP
    let _ = device.SetSamplerState(0, D3DSAMP_ADDRESSV, 3);
    let _ = device.SetFVF(OVERLAY_FVF);
    let _ = device.SetTexture(0, tex);

    let vw = view_w as f32;
    let vh = view_h as f32;
    let x = ((vw - tw as f32) * 0.5).round();
    // Sit just below the bar (bar is at 0.95 * height) so it clears the WARZONE logo.
    let bar_h = (vh * 0.0045).max(3.0);
    let y = (vh * 0.95 + bar_h + vh * 0.015).round();
    let o = -0.5_f32;
    let verts = [
        Vertex { x: x + o, y: y + o, z: 0.0, rhw: 1.0, u: 0.0, v: 0.0 },
        Vertex { x: x + tw as f32 + o, y: y + o, z: 0.0, rhw: 1.0, u: 1.0, v: 0.0 },
        Vertex { x: x + o, y: y + th as f32 + o, z: 0.0, rhw: 1.0, u: 0.0, v: 1.0 },
        Vertex { x: x + tw as f32 + o, y: y + th as f32 + o, z: 0.0, rhw: 1.0, u: 1.0, v: 1.0 },
    ];
    let _ = device.DrawPrimitiveUP(
        D3DPT_TRIANGLESTRIP,
        2,
        verts.as_ptr() as *const c_void,
        std::mem::size_of::<Vertex>() as u32,
    );
}

/// Rasterize (when the phrase changes) and cache a texture for the status text.
unsafe fn ensure_text_texture(
    device: &IDirect3DDevice9,
    device_ptr: *mut c_void,
    text: &str,
    px: i32,
) -> Option<(*mut c_void, u32, u32)> {
    let hash = str_hash(text);
    let cached = TXT_TEX_PTR.load(Ordering::SeqCst);
    if cached != 0
        && TXT_TEX_DEVICE.load(Ordering::SeqCst) == device_ptr as usize
        && TXT_HASH.load(Ordering::SeqCst) == hash
    {
        return Some((cached as *mut c_void, TXT_W.load(Ordering::SeqCst), TXT_H.load(Ordering::SeqCst)));
    }

    let (w, h, rgba) = text::rasterize_nv(text, px)?;
    let raw = create_texture_from_rgba(device, w, h, &rgba)?;

    let previous = TXT_TEX_PTR.swap(0, Ordering::SeqCst);
    if previous != 0 && TXT_TEX_DEVICE.load(Ordering::SeqCst) == device_ptr as usize {
        drop(IDirect3DTexture9::from_raw(previous as *mut c_void));
    }

    TXT_TEX_PTR.store(raw as usize, Ordering::SeqCst);
    TXT_TEX_DEVICE.store(device_ptr as usize, Ordering::SeqCst);
    TXT_W.store(w, Ordering::SeqCst);
    TXT_H.store(h, Ordering::SeqCst);
    TXT_HASH.store(hash, Ordering::SeqCst);
    Some((raw, w, h))
}

/// Upload an RGBA buffer (R,G,B,A order) into a managed D3D texture, preserving alpha.
unsafe fn create_texture_from_rgba(
    device: &IDirect3DDevice9,
    w: u32,
    h: u32,
    rgba: &[u8],
) -> Option<*mut c_void> {
    if w == 0 || h == 0 || rgba.len() < (w as usize * h as usize * 4) {
        return None;
    }
    let mut texture: Option<IDirect3DTexture9> = None;
    device
        .CreateTexture(
            w,
            h,
            1,
            0,
            D3DFMT_A8R8G8B8,
            D3DPOOL_MANAGED,
            &mut texture,
            std::ptr::null_mut::<HANDLE>(),
        )
        .ok()?;
    let texture = texture?;

    let mut locked = D3DLOCKED_RECT::default();
    texture.LockRect(0, &mut locked, std::ptr::null(), 0).ok()?;
    let pitch = locked.Pitch as usize;
    let dst = locked.pBits as *mut u8;
    for y in 0..h as usize {
        for x in 0..w as usize {
            let s = (y * w as usize + x) * 4;
            let d = y * pitch + x * 4;
            *dst.add(d) = rgba[s + 2]; // B
            *dst.add(d + 1) = rgba[s + 1]; // G
            *dst.add(d + 2) = rgba[s]; // R
            *dst.add(d + 3) = rgba[s + 3]; // A
        }
    }
    let _ = texture.UnlockRect(0);
    Some(texture.into_raw())
}

unsafe fn draw_rect(device: &IDirect3DDevice9, x: f32, y: f32, w: f32, h: f32, color: u32) {
    let o = -0.5_f32;
    let verts = [
        ColorVertex { x: x + o, y: y + o, z: 0.0, rhw: 1.0, color },
        ColorVertex { x: x + w + o, y: y + o, z: 0.0, rhw: 1.0, color },
        ColorVertex { x: x + o, y: y + h + o, z: 0.0, rhw: 1.0, color },
        ColorVertex { x: x + w + o, y: y + h + o, z: 0.0, rhw: 1.0, color },
    ];
    let _ = device.DrawPrimitiveUP(
        D3DPT_TRIANGLESTRIP,
        2,
        verts.as_ptr() as *const c_void,
        std::mem::size_of::<ColorVertex>() as u32,
    );
}

unsafe fn ensure_texture(
    device: &IDirect3DDevice9,
    device_ptr: *mut c_void,
) -> Option<(*mut c_void, u32, u32)> {
    let cached = TEX_PTR.load(Ordering::SeqCst);
    if cached != 0 && TEX_DEVICE.load(Ordering::SeqCst) == device_ptr as usize {
        return Some((cached as *mut c_void, TEX_W.load(Ordering::SeqCst), TEX_H.load(Ordering::SeqCst)));
    }

    let (sw, sh) = splash::source_size()?;
    let rgba = splash::source_rgba()?;
    if sw == 0 || sh == 0 || rgba.len() < (sw as usize * sh as usize * 4) {
        return None;
    }

    let mut texture: Option<IDirect3DTexture9> = None;
    device
        .CreateTexture(
            sw,
            sh,
            1,
            0,
            D3DFMT_A8R8G8B8,
            D3DPOOL_MANAGED,
            &mut texture,
            std::ptr::null_mut::<HANDLE>(),
        )
        .ok()?;
    let texture = texture?;

    let mut locked = D3DLOCKED_RECT::default();
    texture.LockRect(0, &mut locked, std::ptr::null(), 0).ok()?;
    let pitch = locked.Pitch as usize;
    let dst = locked.pBits as *mut u8;
    for y in 0..sh as usize {
        for x in 0..sw as usize {
            let s = (y * sw as usize + x) * 4;
            let d = y * pitch + x * 4;
            // D3DFMT_A8R8G8B8 little-endian byte order is B,G,R,A.
            *dst.add(d) = rgba[s + 2];
            *dst.add(d + 1) = rgba[s + 1];
            *dst.add(d + 2) = rgba[s];
            *dst.add(d + 3) = 255;
        }
    }
    let _ = texture.UnlockRect(0);

    let previous = TEX_PTR.swap(0, Ordering::SeqCst);
    if previous != 0 {
        drop(IDirect3DTexture9::from_raw(previous as *mut c_void));
    }

    let raw = texture.into_raw();
    TEX_PTR.store(raw as usize, Ordering::SeqCst);
    TEX_DEVICE.store(device_ptr as usize, Ordering::SeqCst);
    TEX_W.store(sw, Ordering::SeqCst);
    TEX_H.store(sh, Ordering::SeqCst);

    Some((raw, sw, sh))
}

/// 1xN texture: one dark scanline followed by transparent rows, tiled vertically.
unsafe fn ensure_scanline_texture(
    device: &IDirect3DDevice9,
    device_ptr: *mut c_void,
) -> Option<*mut c_void> {
    let cached = SCAN_TEX_PTR.load(Ordering::SeqCst);
    if cached != 0 && SCAN_TEX_DEVICE.load(Ordering::SeqCst) == device_ptr as usize {
        return Some(cached as *mut c_void);
    }

    let h = SCANLINE_PERIOD.max(2);
    let mut texture: Option<IDirect3DTexture9> = None;
    device
        .CreateTexture(
            1,
            h,
            1,
            0,
            D3DFMT_A8R8G8B8,
            D3DPOOL_MANAGED,
            &mut texture,
            std::ptr::null_mut::<HANDLE>(),
        )
        .ok()?;
    let texture = texture?;

    let mut locked = D3DLOCKED_RECT::default();
    texture.LockRect(0, &mut locked, std::ptr::null(), 0).ok()?;
    let pitch = locked.Pitch as usize;
    let dst = locked.pBits as *mut u8;
    for y in 0..h as usize {
        let d = y * pitch;
        // B, G, R, A. First row is the dark line; the rest are fully transparent.
        let alpha = if y == 0 { SCANLINE_ALPHA } else { 0 };
        *dst.add(d) = 0;
        *dst.add(d + 1) = 0;
        *dst.add(d + 2) = 0;
        *dst.add(d + 3) = alpha;
    }
    let _ = texture.UnlockRect(0);

    let previous = SCAN_TEX_PTR.swap(0, Ordering::SeqCst);
    if previous != 0 {
        drop(IDirect3DTexture9::from_raw(previous as *mut c_void));
    }

    let raw = texture.into_raw();
    SCAN_TEX_PTR.store(raw as usize, Ordering::SeqCst);
    SCAN_TEX_DEVICE.store(device_ptr as usize, Ordering::SeqCst);
    Some(raw)
}

unsafe fn note_title(device: &IDirect3DDevice9) {
    let mut params = D3DDEVICE_CREATION_PARAMETERS::default();
    if device.GetCreationParameters(&mut params).is_err() {
        return;
    }
    let hwnd = params.hFocusWindow;
    if hwnd.0 == 0 {
        return;
    }
    let mut buf = [0u16; 256];
    let len = GetWindowTextW(hwnd, &mut buf);
    if len > 0 {
        splash::note_game_title(&String::from_utf16_lossy(&buf[..len as usize]));
    }
}
