//! Safety net for SA-MP's anti-tamper penalty (see samp_ac.rs): when samp.dll
//! catches a change in the checked vehicle / ped memory it NOPs GTA's input code
//! (0x541DF5, 0x53F417, 0x6194A0) through +0xC5C10 and bumps its counter at
//! +0x2ACA60, without changing the cursor mode. The player keeps rendering but no
//! key works. GTA's input comes back only through CGame::ProcessInputEnabling
//! (+0xA0410), which restores it once when the cursor mode is 0 and its countdown
//! (CGame+0x65) reaches 0: closing the chat (SetCursorMode(0, 1), +0xA0530) arms
//! that countdown, but only coming from another mode, so we replay the open +
//! close pair across two frames (mode 2, then mode 0).
//!
//! samp_ac.rs keeps our own writes from triggering the penalty; this only runs if
//! the counter still goes up, and logs it so the cause can be found. It used to run
//! every time a custom car appeared (before the real cause was known).
//! omp-cef hooks SetCursorMode (it starts with a jmp at runtime); the chat goes
//! through that hook too, so a jmp at the start is accepted.

use crate::{log, net};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

const OFF_CGAME: usize = 0x2A_CA3C;
const OFF_CINPUT: usize = 0x2A_CA14;
const OFF_SET_CURSOR_MODE: usize = 0xA_0530;
/// samp.dll anti-tamper penalties so far (incremented before each +0xC5C10 call).
const OFF_PENALTIES: usize = 0x2A_CA60;
/// push ebp / mov ebp,esp / mov eax,[ebp+8] / cmp eax,2
const SET_CURSOR_MODE_PROLOGUE: [u8; 9] = [0x55, 0x8B, 0xEC, 0x8B, 0x45, 0x08, 0x83, 0xF8, 0x02];
const CGAME_CURSOR_MODE: usize = 0x61;
const CINPUT_ENABLED: usize = 0x14E0;
/// Retry if the chat is open or a UI holds the cursor when the penalty lands.
const RETRY_MS: u64 = 500;

static LAST_MODE: AtomicU64 = AtomicU64::new(u64::MAX);
static LAST_PENALTIES: AtomicU32 = AtomicU32::new(u32::MAX);
static DUE_AT: AtomicU64 = AtomicU64::new(0);
/// Set after the "open" half: the next frame runs the "close" half.
static CLOSE_NEXT: AtomicBool = AtomicBool::new(false);

fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

/// Called by vehicles.rs when a custom-model vehicle appears (kept for the log).
pub(crate) fn custom_vehicle_seen() {}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    unsafe {
        let base = net::samp_base();
        if base == 0 || !net::samp_supported(base) {
            return;
        }
        let game: usize = rd(base + OFF_CGAME);
        if game == 0 {
            return;
        }
        let mode = rd::<u32>(game + CGAME_CURSOR_MODE) as u64;
        if LAST_MODE.swap(mode, Ordering::Relaxed) != mode {
            log::write(&format!("input_fix: samp cursor mode {}", mode));
        }

        let penalties: u32 = rd(base + OFF_PENALTIES);
        let last = LAST_PENALTIES.swap(penalties, Ordering::Relaxed);
        if last != u32::MAX && penalties > last {
            log::write(&format!(
                "input_fix: SA-MP anti-tamper penalty (count {} -> {}): input disabled, restoring it",
                last, penalties
            ));
            DUE_AT.store(now_ms(), Ordering::Relaxed);
        }

        let f = base + OFF_SET_CURSOR_MODE;
        if CLOSE_NEXT.swap(false, Ordering::Relaxed) {
            let set_cursor_mode: unsafe extern "thiscall" fn(usize, i32, i32) = std::mem::transmute(f);
            set_cursor_mode(game, 0, 1);
            log::write(&format!(
                "input_fix: replayed chat open+close (mode now {})",
                rd::<u32>(game + CGAME_CURSOR_MODE)
            ));
            return;
        }

        let due = DUE_AT.load(Ordering::Relaxed);
        if due == 0 || now_ms() < due {
            return;
        }
        let input: usize = rd(base + OFF_CINPUT);
        if (input != 0 && rd::<u32>(input + CINPUT_ENABLED) != 0) || mode != 0 {
            // Closing the chat / the UI will restore it; check again later.
            DUE_AT.store(now_ms() + RETRY_MS, Ordering::Relaxed);
            return;
        }
        DUE_AT.store(0, Ordering::Relaxed);
        let head = std::slice::from_raw_parts(f as *const u8, SET_CURSOR_MODE_PROLOGUE.len());
        // Original code, or the jmp omp-cef puts there (same path the chat uses).
        if head != SET_CURSOR_MODE_PROLOGUE && head[0] != 0xE9 {
            log::write("input_fix: SetCursorMode looks different, not calling it");
            return;
        }
        let set_cursor_mode: unsafe extern "thiscall" fn(usize, i32, i32) = std::mem::transmute(f);
        set_cursor_mode(game, 2, 0); // like opening the chat
        CLOSE_NEXT.store(true, Ordering::Relaxed);
    }
}
