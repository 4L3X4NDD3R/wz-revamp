use crate::log;
use once_cell::sync::OnceCell;
use std::path::PathBuf;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::thread;

static EMBEDDED_SPLASH: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/splash.png"));
const SPLASH_HIDE_FILE: &str = "splash_hide";

static LAUNCHER_HIDE: AtomicBool = AtomicBool::new(false);
static FORCE_HIDE: AtomicBool = AtomicBool::new(false);
static TITLE_CHANGED: AtomicBool = AtomicBool::new(false);
static VISIBLE_SINCE_MS: AtomicU64 = AtomicU64::new(0);
static PENDING_HIDE_AT_MS: AtomicU64 = AtomicU64::new(0);
static FADE_START_MS: AtomicU64 = AtomicU64::new(0);
static PROGRESS_BITS: AtomicU32 = AtomicU32::new(0);
/// Splash fade-out duration once a hide is requested.
const FADE_OUT_MS: u64 = 700;

/// Military-style terminal status lines (Spanish content, uppercase, no accents).
const STATUS_PHRASES: [&str; 8] = [
    "ESTABLECIENDO CONEXION SEGURA",
    "PREPARANDO EQUIPAMIENTO",
    "VERIFICANDO CARGADORES",
    "CALIBRANDO VISION NOCTURNA",
    "SINCRONIZANDO ESCUADRON",
    "ASEGURANDO PERIMETRO",
    "CARGANDO ZONA DE COMBATE",
    "DESPLEGANDO UNIDAD",
];
const STATUS_STEP_MS: u64 = 1100;
const AUTO_HIDE_AFTER_MS: u64 = 8_000;
const TITLE_CHECK_AFTER_MS: u64 = 4_000;
/// Keep covering OMP briefly after title changes (OMP D3D splash may still be visible).
const TITLE_HIDE_GRACE_MS: u64 = 1_500;
static DECODED_RGBA: OnceCell<Vec<u8>> = OnceCell::new();
static TITLE_BASELINE: Mutex<Option<String>> = Mutex::new(None);
static SOURCE_W: OnceCell<u32> = OnceCell::new();
static SOURCE_H: OnceCell<u32> = OnceCell::new();

pub fn has_splash_image() -> bool {
    !EMBEDDED_SPLASH.is_empty() || resolve_splash_path().is_some()
}

pub fn preload_image() {
    thread::spawn(|| {
        if let Some((w, h, raw)) = load_rgba_image() {
            let _ = SOURCE_W.set(w);
            let _ = SOURCE_H.set(h);
            if DECODED_RGBA.set(raw).is_ok() {
                log::write(&format!("splash: image ready {}x{}", w, h));
            }
        } else {
            log::write("splash: image decode failed");
        }
    });
}

pub fn source_size() -> Option<(u32, u32)> {
    Some((SOURCE_W.get()?.clone(), SOURCE_H.get()?.clone()))
}

pub fn source_rgba() -> Option<&'static [u8]> {
    DECODED_RGBA.get().map(|v| v.as_slice())
}

pub fn clear_launcher_hide_flag() {
    LAUNCHER_HIDE.store(false, Ordering::SeqCst);
    FORCE_HIDE.store(false, Ordering::SeqCst);
    TITLE_CHANGED.store(false, Ordering::SeqCst);
    VISIBLE_SINCE_MS.store(0, Ordering::SeqCst);
    PENDING_HIDE_AT_MS.store(0, Ordering::SeqCst);
    FADE_START_MS.store(0, Ordering::SeqCst);
    PROGRESS_BITS.store(0, Ordering::SeqCst);
    if let Ok(mut base) = TITLE_BASELINE.lock() {
        *base = None;
    }
    if let Ok(local) = std::env::var("LOCALAPPDATA") {
        for subdir in [crate::LAUNCHER_DATA_DIR] {
            let flag = PathBuf::from(&local)
                .join(subdir)
                .join("warzone")
                .join(SPLASH_HIDE_FILE);
            let _ = std::fs::remove_file(flag);
        }
    }
}

pub fn sync_hide_from_disk() {
    if let Ok(local) = std::env::var("LOCALAPPDATA") {
        for subdir in [crate::LAUNCHER_DATA_DIR] {
            let flag = PathBuf::from(&local)
                .join(subdir)
                .join("warzone")
                .join(SPLASH_HIDE_FILE);
            if flag.is_file() {
                if !LAUNCHER_HIDE.load(Ordering::SeqCst) {
                    log::write("splash: hide signal");
                }
                LAUNCHER_HIDE.store(true, Ordering::SeqCst);
                return;
            }
        }
    }
}

pub fn mark_visible() {
    if VISIBLE_SINCE_MS.load(Ordering::SeqCst) == 0 {
        VISIBLE_SINCE_MS.store(now_ms(), Ordering::SeqCst);
    }
}

pub fn note_game_title(title: &str) {
    let since = VISIBLE_SINCE_MS.load(Ordering::SeqCst);
    if since == 0 {
        return;
    }
    if now_ms().saturating_sub(since) < TITLE_CHECK_AFTER_MS {
        return;
    }
    let trimmed = title.trim();
    if trimmed.is_empty() {
        return;
    }
    if let Ok(mut guard) = TITLE_BASELINE.lock() {
        if let Some(base) = guard.as_ref() {
            if base != trimmed {
                TITLE_CHANGED.store(true, Ordering::SeqCst);
                let hide_at = now_ms().saturating_add(TITLE_HIDE_GRACE_MS);
                let prev = PENDING_HIDE_AT_MS.load(Ordering::SeqCst);
                if prev == 0 {
                    PENDING_HIDE_AT_MS.store(hide_at, Ordering::SeqCst);
                    log::write("splash: hide scheduled on title change");
                }
            }
        } else {
            *guard = Some(trimmed.to_string());
        }
    }
}

fn hide_requested() -> bool {
    if LAUNCHER_HIDE.load(Ordering::SeqCst) || FORCE_HIDE.load(Ordering::SeqCst) {
        return true;
    }
    let pending = PENDING_HIDE_AT_MS.load(Ordering::SeqCst);
    if pending > 0 && now_ms() >= pending {
        FORCE_HIDE.store(true, Ordering::SeqCst);
        log::write("splash: hide on title change");
        return true;
    }
    let since = VISIBLE_SINCE_MS.load(Ordering::SeqCst);
    if since > 0 && now_ms().saturating_sub(since) >= AUTO_HIDE_AFTER_MS {
        FORCE_HIDE.store(true, Ordering::SeqCst);
        log::write("splash: auto hide timeout");
        return true;
    }
    false
}

/// Overlay opacity to draw with: eases in at startup, holds at 1.0, then eases out
/// over FADE_OUT_MS once a hide is requested, returning `None` when fully hidden.
pub fn overlay_alpha() -> Option<f32> {
    if hide_requested() {
        let now = now_ms();
        let mut start = FADE_START_MS.load(Ordering::SeqCst);
        if start == 0 {
            FADE_START_MS.store(now, Ordering::SeqCst);
            start = now;
        }
        let elapsed = now.saturating_sub(start);
        if elapsed >= FADE_OUT_MS {
            return None;
        }
        let t = elapsed as f32 / FADE_OUT_MS as f32;
        return Some(1.0 - smoothstep(t));
    }

    Some(1.0)
}

fn smoothstep(t: f32) -> f32 {
    let t = t.clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Milliseconds since the splash first drew (0 before the first frame).
pub fn visible_elapsed_ms() -> u64 {
    let since = VISIBLE_SINCE_MS.load(Ordering::SeqCst);
    if since == 0 {
        0
    } else {
        now_ms().saturating_sub(since)
    }
}

/// Current military status line, advancing over time and locking to the final
/// deploy phrase once the engine is ready / hide is requested.
pub fn status_text() -> &'static str {
    if LAUNCHER_HIDE.load(Ordering::SeqCst)
        || FORCE_HIDE.load(Ordering::SeqCst)
        || TITLE_CHANGED.load(Ordering::SeqCst)
    {
        return STATUS_PHRASES[STATUS_PHRASES.len() - 1];
    }
    let since = VISIBLE_SINCE_MS.load(Ordering::SeqCst);
    if since == 0 {
        return STATUS_PHRASES[0];
    }
    let idx = (now_ms().saturating_sub(since) / STATUS_STEP_MS) as usize;
    // Keep the last phrase reserved for the deploy milestone.
    let max = STATUS_PHRASES.len() - 2;
    STATUS_PHRASES[idx.min(max)]
}

/// Milestone-interpolated load progress in 0.0..=1.0.
/// Real anchors: visible start, GTA title change (engine ready), hide signal (done).
/// The middle is eased smoothly so it always feels alive without jumping.
pub fn progress() -> f32 {
    let since = VISIBLE_SINCE_MS.load(Ordering::SeqCst);
    if since == 0 {
        return 0.0;
    }
    let elapsed = now_ms().saturating_sub(since) as f32;

    let target = if LAUNCHER_HIDE.load(Ordering::SeqCst) || FORCE_HIDE.load(Ordering::SeqCst) {
        1.0
    } else if TITLE_CHANGED.load(Ordering::SeqCst) {
        0.97
    } else {
        // Asymptotic creep toward 0.75 (never reaches it until a real milestone).
        0.75 * (1.0 - (-elapsed / 4500.0).exp())
    };

    let mut current = f32::from_bits(PROGRESS_BITS.load(Ordering::SeqCst));
    if !current.is_finite() {
        current = 0.0;
    }
    current += (target - current) * 0.10;
    if current < 0.0 {
        current = 0.0;
    }
    if current > 1.0 {
        current = 1.0;
    }
    PROGRESS_BITS.store(current.to_bits(), Ordering::SeqCst);
    current
}

fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

fn load_rgba_image() -> Option<(u32, u32, Vec<u8>)> {
    if !EMBEDDED_SPLASH.is_empty() {
        if let Ok(img) = image::load_from_memory(EMBEDDED_SPLASH) {
            let rgba = img.to_rgba8();
            let (w, h) = rgba.dimensions();
            return Some((w, h, rgba.into_raw()));
        }
    }
    let path = resolve_splash_path()?;
    let rgba = image::open(&path).ok()?.to_rgba8();
    let (w, h) = rgba.dimensions();
    Some((w, h, rgba.into_raw()))
}

fn resolve_splash_path() -> Option<PathBuf> {
    let key = windows::core::w!("WARZONE_SPLASH_PATH");
    let mut buf = vec![0u16; 1024];
    let len = unsafe {
        windows::Win32::System::Environment::GetEnvironmentVariableW(key, Some(&mut buf))
    };
    if len == 0 || len as usize >= buf.len() {
        return None;
    }
    let path = PathBuf::from(String::from_utf16_lossy(&buf[..len as usize]));
    if path.is_file() {
        Some(path)
    } else {
        None
    }
}
