//! Optional night-vision sound played once when the splash appears.
//! The WAV is embedded at build time from launcher/nvsound.wav (empty when absent).

use crate::log;
use std::sync::atomic::{AtomicBool, Ordering};
use windows::core::PCWSTR;
use windows::Win32::Foundation::HMODULE;
use windows::Win32::Media::Audio::{PlaySoundW, SND_ASYNC, SND_MEMORY, SND_NODEFAULT};

static EMBEDDED_SOUND: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/nvsound.wav"));

static PLAYED: AtomicBool = AtomicBool::new(false);
static STOPPED: AtomicBool = AtomicBool::new(false);

fn has_sound() -> bool {
    // A valid WAV is at least a RIFF header (44 bytes); the placeholder is empty.
    EMBEDDED_SOUND.len() > 44
}

pub fn play_once() {
    if !has_sound() || PLAYED.swap(true, Ordering::SeqCst) {
        return;
    }
    unsafe {
        let _ = PlaySoundW(
            PCWSTR(EMBEDDED_SOUND.as_ptr() as *const u16),
            HMODULE(0),
            SND_MEMORY | SND_ASYNC | SND_NODEFAULT,
        );
    }
    log::write("audio: nv sound started");
}

/// Stops playback early if the splash is dismissed before the clip ends.
pub fn stop() {
    if !has_sound() || STOPPED.swap(true, Ordering::SeqCst) {
        return;
    }
    unsafe {
        let _ = PlaySoundW(PCWSTR::null(), HMODULE(0), SND_ASYNC);
    }
    log::write("audio: nv sound stopped");
}
