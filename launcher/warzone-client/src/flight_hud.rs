//! Flight HUD for pilots (server -> client: WZ-UI command 13).
//!
//! Two marks drawn natively on the backbuffer every frame, so they follow the camera
//! with no delay (the CEF UI lags a few frames behind, which would make an aiming
//! mark trail the target):
//!   * the boresight "W": where the nose points. The aim line (vehicle position along
//!     its forward vector, the way the Hunter's minigun and rockets fire) is traced
//!     against the world with CWorld::ProcessLineOfSight and the mark sits on the hit
//!     point, so close targets get no third-person parallax. Without a hit it is
//!     projected AIM_RANGE metres ahead;
//!   * the flight path marker (circle with wings): where the aircraft is really going,
//!     its velocity direction projected far ahead. Hidden when it barely moves.
//! Both turn with the aircraft's roll as seen on screen. A mark that leaves the
//! central circle (CLAMP_RADIUS of the screen height) is pinned to its edge and
//! blinks, with a faint ghost at its real position.
//!
//! Projection: same as SA-MP's name tags. TheCamera.m_mViewMatrix (0xB6FA2C) is
//! RenderWare's view matrix, already scaled so that x/z and y/z fall in 0..1 of
//! RsGlobal's screen size (0xC17044 / 0xC17048).
//!
//! H toggles the marks while the server has them on (pilot): only when the game has
//! the keyboard (window in front, no menu, no SA-MP chat input, cursor mode 0, so not
//! while typing in the WZ chat or using a CEF screen). The choice lasts for the
//! connection and is reset when it drops.
//!
//! Read-only on the pools except for the scan codes ProcessLineOfSight stamps on the
//! entities it visits: tick() runs before samp_ac::resync() for that reason. The
//! drawing (draw()) touches only D3D.

use crate::{log, net};
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU8, Ordering};
use std::sync::Mutex;
use std::time::{SystemTime, UNIX_EPOCH};

use windows::core::Interface;
use windows::Win32::Graphics::Direct3D9::{
    IDirect3DDevice9, D3DBACKBUFFER_TYPE_MONO, D3DPT_TRIANGLELIST, D3DSURFACE_DESC, D3DRS_ALPHABLENDENABLE, D3DRS_ALPHATESTENABLE,
    D3DRS_CULLMODE, D3DRS_DESTBLEND, D3DRS_FOGENABLE, D3DRS_LIGHTING, D3DRS_SCISSORTESTENABLE,
    D3DRS_SRCBLEND, D3DRS_SRGBWRITEENABLE, D3DRS_STENCILENABLE, D3DRS_ZENABLE, D3DRS_ZWRITEENABLE,
    D3DSBT_ALL, D3DTSS_ALPHAARG1, D3DTSS_ALPHAOP, D3DTSS_COLORARG1, D3DTSS_COLOROP, D3DVIEWPORT9,
};

/// CWorld::Players[0].m_pPed.
const LOCAL_PED: usize = 0xB7_CD98;
/// CPed::m_pVehicle.
const PED_VEHICLE: usize = 0x58C;
/// CVehicle::m_pDriver.
const VEH_DRIVER: usize = 0x460;
/// CPlaceable::m_matrix (CMatrixLink*): right +0x00, forward +0x10, up +0x20, pos +0x30.
const ENT_MATRIX: usize = 0x14;
/// CPhysical::m_vecMoveSpeed (units per 1/50 s).
const PHYS_MOVE_SPEED: usize = 0x44;
/// CMenuManager::m_bMenuActive.
const MENU_ACTIVE: usize = 0xBA_67A4;
/// TheCamera.m_mViewMatrix.
const VIEW_MATRIX: usize = 0xB6_FA2C;
/// RsGlobal.maximumWidth / maximumHeight.
const RS_WIDTH: usize = 0xC1_7044;
const RS_HEIGHT: usize = 0xC1_7048;
/// CWorld::ProcessLineOfSight(origin, target, CColPoint&, CEntity*&, buildings, vehicles,
/// peds, objects, dummies, seeThrough, cameraIgnore, shootThrough), cdecl.
const PROCESS_LINE_OF_SIGHT: usize = 0x56_BA00;
/// CWorld::pIgnoreEntity: the entity ProcessLineOfSight skips.
const IGNORE_ENTITY: usize = 0xB7_CD68;

/// Metres the aim line is traced (and the fallback distance of the W).
const AIM_RANGE: f32 = 400.0;
/// The trace starts this far ahead of the vehicle's centre, past its own nose.
const AIM_START: f32 = 4.0;
/// The velocity mark is projected this far ahead (a direction, in practice).
const FAR: f32 = 2000.0;
/// Below this speed (m/s) the flight path is meaningless (hovering, taxiing).
const MIN_PATH_SPEED: f32 = 4.0;
/// Radius of the central circle, as a fraction of the screen height (144 / 448 in the
/// original CLEO HUD this replicates).
const CLAMP_RADIUS: f32 = 0.32;
const BLINK_MS: u64 = 250;

const GREEN: u32 = 0x40FF40;
const ALPHA_MAIN: f32 = 0.80;
const ALPHA_GHOST: f32 = 0.28;
const OUTLINE: u32 = 0x000000;
const ALPHA_OUTLINE: f32 = 0.45;

const FVF_COLOR: u32 = 0x004 | 0x040; // XYZRHW | DIFFUSE

static WANT: AtomicBool = AtomicBool::new(false);
/// The pilot hid the marks with H.
static USER_HIDDEN: AtomicBool = AtomicBool::new(false);
static H_DOWN: AtomicBool = AtomicBool::new(false);
const VK_H: i32 = 0x48;
// samp.dll 0.3.DL-R1 (same as input_fix.rs): CGame* (+0x61 cursor mode), CInput* (+0x14E0 open).
const OFF_CGAME: usize = 0x2A_CA3C;
const OFF_CINPUT: usize = 0x2A_CA14;
const CGAME_CURSOR_MODE: usize = 0x61;
const CINPUT_ENABLED: usize = 0x14E0;

#[derive(Clone, Copy)]
struct Mark {
    /// Screen position in RsGlobal pixels.
    x: f32,
    y: f32,
}

#[derive(Clone, Copy)]
struct Frame {
    boresight: Option<Mark>,
    path: Option<Mark>,
    /// Roll of the aircraft on screen (radians, 0 = level).
    roll: f32,
    screen_w: f32,
    screen_h: f32,
    /// Helicopter: nose and flight path sit far apart (nose down, moving level), so the
    /// marks roam the whole screen instead of being pinned to the central circle.
    heli: bool,
}

/// Aircraft kind from WZ-UI 13: 1 plane, 2 helicopter.
static KIND: AtomicU8 = AtomicU8::new(0);
const KIND_HELI: u8 = 2;
/// Helicopters: margin of the screen rectangle the marks are kept in (fraction of the height).
const SCREEN_MARGIN: f32 = 0.06;

static FRAME: Mutex<Option<Frame>> = Mutex::new(None);

/// WZ-UI command 13: 0 off, 1 plane, 2 helicopter (older servers send 1 for any aircraft).
pub(crate) fn set_enabled(kind: u8) {
    let on = kind != 0;
    let was = KIND.swap(kind, Ordering::Relaxed);
    WANT.store(on, Ordering::Relaxed);
    if was != kind {
        let what = match kind {
            0 => "off",
            KIND_HELI => "on (helicopter)",
            _ => "on (plane)",
        };
        log::write(&format!("flight_hud: server asks it {}", what));
    }
}

/// The connection dropped.
pub(crate) fn reset() {
    WANT.store(false, Ordering::Relaxed);
    KIND.store(0, Ordering::Relaxed);
    USER_HIDDEN.store(false, Ordering::Relaxed);
    if let Ok(mut f) = FRAME.lock() {
        *f = None;
    }
}

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

unsafe fn rd_vec(addr: usize) -> [f32; 3] {
    [rd(addr), rd(addr + 4), rd(addr + 8)]
}

fn add(a: [f32; 3], b: [f32; 3], k: f32) -> [f32; 3] {
    [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k]
}

fn len(a: [f32; 3]) -> f32 {
    (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt()
}

/// World -> RsGlobal screen pixels; None when behind (or too close to) the camera.
unsafe fn project(p: [f32; 3], sw: f32, sh: f32) -> Option<Mark> {
    let m: [f32; 16] = rd(VIEW_MATRIX);
    let x = p[0] * m[0] + p[1] * m[4] + p[2] * m[8] + m[12];
    let y = p[0] * m[1] + p[1] * m[5] + p[2] * m[9] + m[13];
    let z = p[0] * m[2] + p[1] * m[6] + p[2] * m[10] + m[14];
    if !(z > 1.0) || !x.is_finite() || !y.is_finite() {
        return None;
    }
    Some(Mark { x: x / z * sw, y: y / z * sh })
}

type LineOfSightFn = unsafe extern "C" fn(
    *const [f32; 3],
    *const [f32; 3],
    *mut u8,
    *mut usize,
    u32,
    u32,
    u32,
    u32,
    u32,
    u32,
    u32,
    u32,
) -> u8;

/// First thing the aim line hits (buildings, vehicles, objects), skipping our own
/// vehicle; None when nothing is in range.
unsafe fn trace(from: [f32; 3], to: [f32; 3], own: usize) -> Option<[f32; 3]> {
    let f: LineOfSightFn = std::mem::transmute(PROCESS_LINE_OF_SIGHT);
    // CColPoint is 0x2C bytes; the hit position is its first CVector.
    let mut col = [0u8; 0x40];
    let mut entity: usize = 0;
    let ignore = IGNORE_ENTITY as *mut usize;
    let saved = *ignore;
    *ignore = own;
    let hit = f(&from, &to, col.as_mut_ptr(), &mut entity, 1, 1, 0, 1, 0, 1, 0, 1) != 0;
    *ignore = saved;
    if !hit {
        return None;
    }
    let p = [
        f32::from_le_bytes([col[0], col[1], col[2], col[3]]),
        f32::from_le_bytes([col[4], col[5], col[6], col[7]]),
        f32::from_le_bytes([col[8], col[9], col[10], col[11]]),
    ];
    p.iter().all(|v| v.is_finite()).then_some(p)
}

/// Called once per frame from the Present hook, before samp_ac::resync().
pub(crate) fn tick() {
    let want = WANT.load(Ordering::Relaxed);
    if want {
        unsafe { poll_toggle() };
    }
    let frame = if want && !USER_HIDDEN.load(Ordering::Relaxed) { unsafe { compute() } } else { None };
    if let Ok(mut f) = FRAME.lock() {
        *f = frame;
    }
}

/// The keyboard belongs to the game: no menu, no SA-MP chat input, no cursor (CEF
/// screens, WZ chat typing) and our window in front.
unsafe fn keyboard_free() -> bool {
    use windows::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowThreadProcessId};
    if rd::<u8>(MENU_ACTIVE) != 0 {
        return false;
    }
    let fg = GetForegroundWindow();
    let mut pid = 0u32;
    GetWindowThreadProcessId(fg, Some(&mut pid));
    if pid != std::process::id() {
        return false;
    }
    let base = net::samp_base();
    if base == 0 || !net::samp_supported(base) {
        return false;
    }
    let game: usize = rd(base + OFF_CGAME);
    if game == 0 || rd::<u32>(game + CGAME_CURSOR_MODE) != 0 {
        return false;
    }
    let input: usize = rd(base + OFF_CINPUT);
    input == 0 || rd::<u32>(input + CINPUT_ENABLED) == 0
}

/// H pressed (edge) with the keyboard free: show / hide the marks.
unsafe fn poll_toggle() {
    use windows::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;
    let down = (GetAsyncKeyState(VK_H) as u16 & 0x8000) != 0;
    if H_DOWN.swap(down, Ordering::Relaxed) || !down || !keyboard_free() {
        return;
    }
    let hidden = !USER_HIDDEN.load(Ordering::Relaxed);
    USER_HIDDEN.store(hidden, Ordering::Relaxed);
    log::write(&format!("flight_hud: H pressed, marks {}", if hidden { "hidden" } else { "shown" }));
}

unsafe fn compute() -> Option<Frame> {
    if rd::<u8>(MENU_ACTIVE) != 0 {
        return None;
    }
    let ped: usize = rd(LOCAL_PED);
    if ped == 0 {
        return None;
    }
    let veh: usize = rd(ped + PED_VEHICLE);
    if veh == 0 || rd::<usize>(veh + VEH_DRIVER) != ped {
        return None;
    }
    let mat: usize = rd(veh + ENT_MATRIX);
    if mat == 0 {
        return None;
    }
    let sw = rd::<i32>(RS_WIDTH) as f32;
    let sh = rd::<i32>(RS_HEIGHT) as f32;
    if sw < 1.0 || sh < 1.0 {
        return None;
    }

    let right = rd_vec(mat);
    let fwd = rd_vec(mat + 0x10);
    let pos = rd_vec(mat + 0x30);
    if len(fwd) < 0.5 {
        return None;
    }

    // Boresight: on what the guns would hit, or far ahead.
    let start = add(pos, fwd, AIM_START);
    let end = add(pos, fwd, AIM_RANGE);
    let aim = trace(start, end, veh).unwrap_or(end);
    let boresight = project(aim, sw, sh);

    // Roll as drawn: the screen direction of the aircraft's right wing, far ahead.
    let far = add(pos, fwd, FAR);
    let roll = match (project(far, sw, sh), project(add(far, right, FAR * 0.05), sw, sh)) {
        (Some(a), Some(b)) => (b.y - a.y).atan2(b.x - a.x),
        _ => 0.0,
    };

    // Flight path: the velocity direction.
    let v = rd_vec(veh + PHYS_MOVE_SPEED);
    let speed = len(v);
    let path = if speed * 50.0 >= MIN_PATH_SPEED {
        project(add(pos, v, FAR / speed), sw, sh)
    } else {
        None
    };

    let heli = KIND.load(Ordering::Relaxed) == KIND_HELI;
    Some(Frame { boresight, path, roll, screen_w: sw, screen_h: sh, heli })
}

#[repr(C)]
#[derive(Clone, Copy)]
struct V {
    x: f32,
    y: f32,
    z: f32,
    rhw: f32,
    color: u32,
}

fn argb(rgb: u32, alpha: f32) -> u32 {
    let a = (alpha.clamp(0.0, 1.0) * 255.0).round() as u32;
    (a << 24) | (rgb & 0x00FF_FFFF)
}

/// A thick segment as two triangles, stretched by half its width at both ends so
/// joints of a polyline close.
fn push_line(out: &mut Vec<V>, a: (f32, f32), b: (f32, f32), w: f32, color: u32) {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let l = (dx * dx + dy * dy).sqrt();
    if l < 0.01 {
        return;
    }
    let (ux, uy) = (dx / l, dy / l);
    let h = w * 0.5;
    let (nx, ny) = (-uy * h, ux * h);
    let (ax, ay) = (a.0 - ux * h, a.1 - uy * h);
    let (bx, by) = (b.0 + ux * h, b.1 + uy * h);
    let v = |x: f32, y: f32| V { x: x - 0.5, y: y - 0.5, z: 0.0, rhw: 1.0, color };
    out.push(v(ax + nx, ay + ny));
    out.push(v(bx + nx, by + ny));
    out.push(v(ax - nx, ay - ny));
    out.push(v(ax - nx, ay - ny));
    out.push(v(bx + nx, by + ny));
    out.push(v(bx - nx, by - ny));
}

/// Shapes in a 640x448 reference frame around (0, 0), y down.
fn boresight_shape() -> Vec<[(f32, f32); 2]> {
    let p = [(-30.0, 0.0), (-14.0, 0.0), (-7.0, 9.0), (0.0, 0.0), (7.0, 9.0), (14.0, 0.0), (30.0, 0.0)];
    p.windows(2).map(|s| [s[0], s[1]]).collect()
}

fn path_shape() -> Vec<[(f32, f32); 2]> {
    const R: f32 = 7.0;
    const N: usize = 20;
    let mut segs = Vec::with_capacity(N + 3);
    for i in 0..N {
        let a0 = i as f32 / N as f32 * std::f32::consts::TAU;
        let a1 = (i + 1) as f32 / N as f32 * std::f32::consts::TAU;
        segs.push([(R * a0.cos(), R * a0.sin()), (R * a1.cos(), R * a1.sin())]);
    }
    segs.push([(-R, 0.0), (-R - 9.0, 0.0)]);
    segs.push([(R, 0.0), (R + 9.0, 0.0)]);
    segs.push([(0.0, -R), (0.0, -R - 6.0)]);
    segs
}

fn push_shape(
    outline: &mut Vec<V>,
    fill: &mut Vec<V>,
    shape: &[[(f32, f32); 2]],
    at: (f32, f32),
    scale: f32,
    roll: f32,
    alpha: f32,
) {
    let (s, c) = roll.sin_cos();
    let tf = |p: (f32, f32)| {
        let (x, y) = (p.0 * scale, p.1 * scale);
        (at.0 + x * c - y * s, at.1 + x * s + y * c)
    };
    let w = (2.0 * scale).max(1.5);
    for seg in shape {
        let (a, b) = (tf(seg[0]), tf(seg[1]));
        push_line(outline, a, b, w + 2.0, argb(OUTLINE, ALPHA_OUTLINE * alpha / ALPHA_MAIN));
        push_line(fill, a, b, w, argb(GREEN, alpha));
    }
}

/// Where a mark may sit before it is pinned to the edge.
#[derive(Clone, Copy)]
enum Bounds {
    /// Planes: the central circle (radius in pixels).
    Circle(f32),
    /// Helicopters: the screen minus a margin (half width, half height in pixels).
    Rect(f32, f32),
}

/// Mark inside the bounds: drawn as is. Outside: pinned to the edge and blinking; with
/// the central circle also a ghost where it really is (it is still on screen).
fn push_mark(
    outline: &mut Vec<V>,
    fill: &mut Vec<V>,
    shape: &[[(f32, f32); 2]],
    at: (f32, f32),
    center: (f32, f32),
    bounds: Bounds,
    scale: f32,
    roll: f32,
    blink_on: bool,
) {
    let (dx, dy) = (at.0 - center.0, at.1 - center.1);
    let k = match bounds {
        Bounds::Circle(r) => {
            let d = (dx * dx + dy * dy).sqrt();
            if d <= r {
                1.0
            } else {
                r / d
            }
        }
        Bounds::Rect(hw, hh) => {
            let kx = if dx.abs() > hw { hw / dx.abs() } else { 1.0 };
            let ky = if dy.abs() > hh { hh / dy.abs() } else { 1.0 };
            kx.min(ky)
        }
    };
    if k >= 1.0 {
        push_shape(outline, fill, shape, at, scale, roll, ALPHA_MAIN);
        return;
    }
    if matches!(bounds, Bounds::Circle(_)) {
        push_shape(outline, fill, shape, at, scale, roll, ALPHA_GHOST);
    }
    if blink_on {
        let pinned = (center.0 + dx * k, center.1 + dy * k);
        push_shape(outline, fill, shape, pinned, scale, roll, ALPHA_MAIN);
    }
}

static LOG_FIRST: AtomicBool = AtomicBool::new(false);
static LOG_SKIP_REPEAT: AtomicBool = AtomicBool::new(false);
static LOG_SKIP_TARGET: AtomicBool = AtomicBool::new(false);
static LOG_SKIP_VIEWPORT: AtomicBool = AtomicBool::new(false);
/// CTimer::m_FrameCounter.
const FRAME_COUNTER: usize = 0xB7_CB4C;
static LAST_DRAWN_FRAME: AtomicU32 = AtomicU32::new(u32::MAX);

fn log_skip(flag: &AtomicBool, msg: &str) {
    if !flag.swap(true, Ordering::Relaxed) {
        log::write(msg);
    }
}

/// Called from the Present hook after the game's frame (and after samp_ac::resync()).
pub(crate) fn draw(device_ptr: *mut c_void) {
    let Some(frame) = FRAME.lock().ok().and_then(|f| *f) else {
        return;
    };
    if frame.boresight.is_none() && frame.path.is_none() {
        return;
    }
    unsafe {
        let _ = draw_frame(device_ptr, frame);
    }
}

unsafe fn draw_frame(device_ptr: *mut c_void, frame: Frame) -> Option<()> {
    let device = IDirect3DDevice9::from_raw_borrowed(&device_ptr)?;

    // Only on the real back buffer, never on a texture another hook left bound.
    let target = device.GetRenderTarget(0).ok()?;
    let back = device.GetBackBuffer(0, 0, D3DBACKBUFFER_TYPE_MONO).ok()?;
    if target.as_raw() != back.as_raw() {
        log_skip(&LOG_SKIP_TARGET, "flight_hud: render target is not the back buffer, not drawing");
        return None;
    }

    // Once per game frame: Present can run more than once per frame (other hooks in
    // the chain), and a second draw with another viewport showed a shifted, scaled copy.
    let game_frame: u32 = rd(FRAME_COUNTER);
    if LAST_DRAWN_FRAME.swap(game_frame, Ordering::Relaxed) == game_frame {
        log_skip(&LOG_SKIP_REPEAT, "flight_hud: Present called again in the same game frame, not drawing twice");
        return None;
    }
    let mut desc = D3DSURFACE_DESC::default();
    back.GetDesc(&mut desc).ok()?;
    if desc.Width == 0 || desc.Height == 0 {
        return None;
    }
    // Whatever viewport is set at this point belongs to someone else: use the whole screen.
    let mut current = D3DVIEWPORT9::default();
    if device.GetViewport(&mut current).is_ok()
        && (current.X != 0 || current.Y != 0 || current.Width != desc.Width || current.Height != desc.Height)
    {
        log_skip(
            &LOG_SKIP_VIEWPORT,
            &format!(
                "flight_hud: viewport at Present was {}x{} at {},{} (back buffer {}x{}), drawing full screen",
                current.Width, current.Height, current.X, current.Y, desc.Width, desc.Height
            ),
        );
    }
    let vp = D3DVIEWPORT9 { X: 0, Y: 0, Width: desc.Width, Height: desc.Height, MinZ: 0.0, MaxZ: 1.0 };
    let (vw, vh) = (vp.Width as f32, vp.Height as f32);
    let (kx, ky) = (vw / frame.screen_w, vh / frame.screen_h);
    let center = (vp.X as f32 + vw * 0.5, vp.Y as f32 + vh * 0.5);
    let bounds = if frame.heli {
        let m = vh * SCREEN_MARGIN;
        Bounds::Rect(vw * 0.5 - m, vh * 0.5 - m)
    } else {
        Bounds::Circle(vh * CLAMP_RADIUS)
    };
    let scale = vh / 448.0;
    let to_vp = |m: Mark| (vp.X as f32 + m.x * kx, vp.Y as f32 + m.y * ky);
    let now = SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0);
    let blink_on = (now / BLINK_MS) % 2 == 0;

    let mut outline = Vec::with_capacity(256);
    let mut fill = Vec::with_capacity(256);
    if let Some(m) = frame.path {
        push_mark(&mut outline, &mut fill, &path_shape(), to_vp(m), center, bounds, scale, frame.roll, blink_on);
    }
    if let Some(m) = frame.boresight {
        push_mark(&mut outline, &mut fill, &boresight_shape(), to_vp(m), center, bounds, scale, frame.roll, blink_on);
    }
    outline.extend_from_slice(&fill);
    if outline.is_empty() {
        return Some(());
    }

    let state = device.CreateStateBlock(D3DSBT_ALL).ok()?;
    let began = device.BeginScene().is_ok();
    let _ = device.SetViewport(&vp);
    let set = |s, v: u32| {
        let _ = device.SetRenderState(s, v);
    };
    set(D3DRS_ZENABLE, 0);
    set(D3DRS_ZWRITEENABLE, 0);
    set(D3DRS_LIGHTING, 0);
    set(D3DRS_CULLMODE, 1);
    set(D3DRS_ALPHABLENDENABLE, 1);
    set(D3DRS_SRCBLEND, 5);
    set(D3DRS_DESTBLEND, 6);
    set(D3DRS_ALPHATESTENABLE, 0);
    set(D3DRS_FOGENABLE, 0);
    set(D3DRS_STENCILENABLE, 0);
    set(D3DRS_SCISSORTESTENABLE, 0);
    set(D3DRS_SRGBWRITEENABLE, 0);
    let _ = device.SetTexture(0, None);
    let _ = device.SetTextureStageState(0, D3DTSS_COLOROP, 2); // SELECTARG1
    let _ = device.SetTextureStageState(0, D3DTSS_COLORARG1, 0); // DIFFUSE
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAOP, 2);
    let _ = device.SetTextureStageState(0, D3DTSS_ALPHAARG1, 0);
    let _ = device.SetPixelShader(None);
    let _ = device.SetVertexShader(None);
    let _ = device.SetFVF(FVF_COLOR);
    let _ = device.DrawPrimitiveUP(
        D3DPT_TRIANGLELIST,
        (outline.len() / 3) as u32,
        outline.as_ptr() as *const c_void,
        std::mem::size_of::<V>() as u32,
    );
    if began {
        let _ = device.EndScene();
    }
    let _ = state.Apply();
    if !LOG_FIRST.swap(true, Ordering::Relaxed) {
        log::write(&format!("flight_hud: first draw {}x{} (game {}x{})", vp.Width, vp.Height, frame.screen_w, frame.screen_h));
    }
    Some(())
}
