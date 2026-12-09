//! Lines SA-MP prints by itself (screenshot taken, /fpslimit and /headmove
//! answers, client messages) while the player uses the WZ chat.
//!
//! With the WZ chat (CEF) the server never writes to SA-MP's chat, but the
//! client still does, and those lines ended up in the old chat, under the new
//! one. When the server says the WZ chat is on (WZ-UI command 8, argument 1) we
//! hook CChat::AddEntry: every line is kept out of SA-MP's chat and sent to the
//! server (RPC 228), which shows it in the WZ chat. Off again on command 8 with
//! argument 0 or when the connection drops, so disconnect / reconnect messages
//! stay visible in SA-MP's chat.
//!
//! samp.dll 0.3.DL-R1 (SAMP-API 0.3.DL-1):
//!   CChat::AddEntry  +0x67650  thiscall(int type, const char* text,
//!                              const char* prefix, D3DCOLOR text, D3DCOLOR prefix)

use crate::{log, net};
use minhook::MinHook;
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Mutex;

pub(crate) const WZ_CHAT_LINE_RPC_ID: i32 = 228;
const LINE_VERSION: u8 = 1;
const OFF_ADD_ENTRY: usize = 0x67650;
const MAX_TEXT: usize = 143;
const MAX_PREFIX: usize = 27;
const MAX_QUEUED: usize = 32;
const MAX_SENT_PER_FRAME: usize = 8;

type AddEntryFn = unsafe extern "thiscall" fn(*mut c_void, i32, *const u8, *const u8, u32, u32);

static ON: AtomicBool = AtomicBool::new(false);
static WANT_ON: AtomicBool = AtomicBool::new(false);
static HOOK_TRIED: AtomicBool = AtomicBool::new(false);
static ORIGINAL: AtomicUsize = AtomicUsize::new(0);

struct Line {
    text_color: u32,
    prefix_color: u32,
    prefix: Vec<u8>,
    text: Vec<u8>,
}

static QUEUE: Mutex<Vec<Line>> = Mutex::new(Vec::new());

/// From the WZ-UI RPC handler (command 8).
pub(crate) fn set_enabled(on: bool) {
    log::write(&format!("chat_forward: server asks {}", if on { "on" } else { "off" }));
    WANT_ON.store(on, Ordering::SeqCst);
    if !on {
        ON.store(false, Ordering::SeqCst);
    }
}

unsafe fn c_bytes(p: *const u8, max: usize) -> Vec<u8> {
    if p.is_null() {
        return Vec::new();
    }
    let mut out = Vec::new();
    for i in 0..max {
        let b = *p.add(i);
        if b == 0 {
            break;
        }
        out.push(b);
    }
    out
}

unsafe extern "thiscall" fn add_entry_detour(
    chat: *mut c_void,
    kind: i32,
    text: *const u8,
    prefix: *const u8,
    text_color: u32,
    prefix_color: u32,
) {
    if ON.load(Ordering::Relaxed) {
        let line = Line {
            text_color,
            prefix_color,
            prefix: c_bytes(prefix, MAX_PREFIX),
            text: c_bytes(text, MAX_TEXT),
        };
        if !line.text.is_empty() || !line.prefix.is_empty() {
            if let Ok(mut q) = QUEUE.lock() {
                if q.len() < MAX_QUEUED {
                    q.push(line);
                }
            }
        }
        return;
    }
    let original = ORIGINAL.load(Ordering::Relaxed);
    if original != 0 {
        let f: AddEntryFn = std::mem::transmute(original);
        f(chat, kind, text, prefix, text_color, prefix_color);
    }
}

unsafe fn install_hook(base: usize) -> bool {
    let target = (base + OFF_ADD_ENTRY) as *mut c_void;
    let head = std::slice::from_raw_parts(target as *const u8, 8);
    log::write(&format!("chat_forward: AddEntry at {:#x} starts {:02x?}", target as usize, head));
    let trampoline = match MinHook::create_hook(target, add_entry_detour as *mut c_void) {
        Ok(t) => t,
        Err(e) => {
            log::write(&format!("chat_forward: create_hook failed {:?}", e));
            return false;
        }
    };
    ORIGINAL.store(trampoline as usize, Ordering::Relaxed);
    if let Err(e) = MinHook::enable_hook(target) {
        log::write(&format!("chat_forward: enable_hook failed {:?}", e));
        ORIGINAL.store(0, Ordering::Relaxed);
        return false;
    }
    log::write("chat_forward: AddEntry hook installed");
    true
}

unsafe fn send(line: &Line) {
    let mut payload = vec![LINE_VERSION];
    payload.extend_from_slice(&line.text_color.to_le_bytes());
    payload.extend_from_slice(&line.prefix_color.to_le_bytes());
    payload.push(line.prefix.len() as u8);
    payload.extend_from_slice(&line.prefix);
    payload.push(line.text.len() as u8);
    payload.extend_from_slice(&line.text);
    net::send_game_rpc(WZ_CHAT_LINE_RPC_ID, &payload);
}

/// Called once per frame from the Present hook.
pub fn tick() {
    unsafe {
        let base = net::samp_base();
        if base == 0 || !net::samp_supported(base) {
            return;
        }
        let connected = net::rakclient_interface().map(|ri| net::is_connected(ri)).unwrap_or(false);

        if WANT_ON.load(Ordering::Relaxed) {
            if !connected {
                // Connection lost: SA-MP's own chat has to show what happens next.
                WANT_ON.store(false, Ordering::SeqCst);
                ON.store(false, Ordering::SeqCst);
                log::write("chat_forward: off (disconnected)");
            } else if !ON.load(Ordering::Relaxed) {
                if !HOOK_TRIED.swap(true, Ordering::Relaxed) {
                    install_hook(base);
                }
                if ORIGINAL.load(Ordering::Relaxed) != 0 {
                    ON.store(true, Ordering::SeqCst);
                    log::write("chat_forward: on");
                }
            }
        }

        let lines: Vec<Line> = match QUEUE.lock() {
            Ok(mut q) if !q.is_empty() => {
                let n = q.len().min(MAX_SENT_PER_FRAME);
                q.drain(..n).collect()
            }
            _ => return,
        };
        if !connected {
            return;
        }
        for line in &lines {
            send(line);
        }
    }
}
