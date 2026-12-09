//! Warzone Launcher authentication beacon.
//!
//! Only the Warzone Launcher injects this DLL into the game. Right after the game
//! connects, we send a custom RakNet RPC carrying a keyed SHA-256 tag. The server
//! (launcher_auth.pwn) recomputes the tag and kicks anyone who fails to send a
//! valid one, so connecting with any other launcher is rejected.
//!
//! Protocol WZ-AUTH v1 (client -> server, one way):
//!   rpc id  : WZ_AUTH_RPC_ID
//!   payload : u8 version (= WZ_AUTH_VERSION)
//!             u8 tag length (= 64) + ASCII hex tag
//!   tag     : sha256( "WZ1|<name>|<window>" + WZ_AUTH_SECRET ) as lowercase hex
//!   window  : unix_time / WZ_AUTH_WINDOW_SECS
//!
//! The transport mirrors RakHook for SA-MP 0.3.DL: resolve the RakClientInterface
//! from samp.dll and call its `RPC(int*, const char* data, ...)` vtable entry. All
//! calls happen from the Direct3D9 Present hook (the game's main thread).
//!
//! On SA-MP disconnect (e.g. server restart with GTA still open) the sticky DONE /
//! CEF_READY_SENT flags are cleared so the beacon can run again on reconnect
//! (same idea as omp-cef #31 ResetSession).
//!
//! Diagnostics / safety (read from the game process environment, so they can be set
//! by the launcher when running through npm):
//!   WZ_NET_DISABLE=1   fully disables the beacon (use if it crashes the game).
//!   WZ_RPC_INDEX=<n>   overrides the RakClientInterface RPC vtable index (default 25).
//!   WZ_NET_SETTLE_MS=<n> delay after "connected" before the first send (default 1500).
//! Every step is logged (and flushed) to warzone-client.log so a crash can be traced
//! to the exact call that failed.

use crate::log;
use once_cell::sync::OnceCell;
use sha2::{Digest, Sha256};
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};
use windows::core::w;
use windows::Win32::System::LibraryLoader::GetModuleHandleW;

// Shared secret (WZ-AUTH v1). MUST match WZ_AUTH_SECRET in launcher_auth.pwn.
const WZ_AUTH_SECRET: &str = "tgsKuEm2TuadQWjEGWeidtulOdiNq68H5YUH6ijuOnuw4PIH";

const WZ_AUTH_RPC_ID: i32 = 222;
const WZ_CEF_READY_RPC_ID: i32 = 223;
const WZ_AUTH_VERSION: u8 = 1;
const WZ_CEF_READY_VERSION: u8 = 1;
const WZ_AUTH_PROTO: &str = "WZ1";
const WZ_AUTH_WINDOW_SECS: u64 = 30;

// samp.dll offsets for 0.3.DL-R1 (RakHook table, index v03dlr1).
const OFF_SAMP_INFO: usize = 0x2ac_a24;
const OFF_RAKCLIENT_INTERFACE: usize = 0x2c;

// PE AddressOfEntryPoint (RVA) of the 0.3.DL-R1 samp.dll the offsets above belong
// to (same check RakHook uses). If the loaded samp.dll has a different entry point
// the offsets are not valid and we must NOT call into it (would crash the game).
const SAMP_EP_V03DLR1: u32 = 0x0FD_B60;

// RakClientInterface vtable indices (RakNet used by SA-MP 0.3.DL-R1).
//   18 = IsConnected
//   25 = RPC(int*, BitStream*, ...)  <- the real RPC the game uses. omp-cef
//        inline-hooks this entry (vfn[25] prologue is `e9 ...` = jmp into
//        cef.asi) to intercept/forward outgoing RPCs. Sending through it routes
//        our beacon through omp-cef's hook and on to the server like any normal
//        game RPC.
//   26 = a different virtual method (NOT the RPC). Calling it with RPC args
//        jumps through a bad pointer and crashes. (Previous default; was wrong.)
const VT_IS_CONNECTED: usize = 18;
const VT_RPC_BS_DEFAULT: usize = 25;

// RakNet enum values as used by SA-MP (RakNet 2003: UNRELIABLE starts at 6).
const HIGH_PRIORITY: i32 = 1;
const RELIABLE_ORDERED: i32 = 9;

const MAX_ATTEMPTS: u32 = 5;
const ATTEMPT_INTERVAL_MS: u64 = 1500;
const DEFAULT_SETTLE_MS: u64 = 1500;

static DONE: AtomicBool = AtomicBool::new(false);
static CEF_READY_SENT: AtomicBool = AtomicBool::new(false);
static ATTEMPTS: AtomicU32 = AtomicU32::new(0);
static LAST_ATTEMPT_MS: AtomicU64 = AtomicU64::new(0);
static SAMP_BASE: AtomicUsize = AtomicUsize::new(0);
static CONNECTED_AT_MS: AtomicU64 = AtomicU64::new(0);
static LOG_NO_NAME: AtomicBool = AtomicBool::new(false);
static LOG_WAITING: AtomicBool = AtomicBool::new(false);
static LOG_DIAG: AtomicBool = AtomicBool::new(false);
static LOG_ISCONN_CALL: AtomicBool = AtomicBool::new(false);
static LOG_ISCONN_OK: AtomicBool = AtomicBool::new(false);

type IsConnectedFn = unsafe extern "thiscall" fn(*mut c_void) -> bool;

// bool RPC(int* uniqueID, BitStream* bs, PacketPriority, PacketReliability,
//          char orderingChannel, bool shiftTimestamp)
type RpcBsFn = unsafe extern "thiscall" fn(
    *mut c_void, // this (RakClientInterface*)
    *const i32,  // uniqueID
    *mut c_void, // BitStream*
    i32,         // priority
    i32,         // reliability
    i32,         // orderingChannel (char, widened to a 4-byte stack slot)
    i32,         // shiftTimestamp (bool, widened to a 4-byte stack slot)
) -> bool;

/// Memory layout of RakNet::BitStream (RakNet 2003, x86) as used by SA-MP.
/// We only need it to wrap our payload for the RPC send (read-only, copyData=0).
/// Fields are read by samp.dll, not by us, hence dead_code is expected.
#[repr(C)]
#[allow(dead_code)]
struct RakBitStream {
    number_of_bits_used: i32,      // +0x00
    number_of_bits_allocated: i32, // +0x04
    read_offset: i32,              // +0x08
    data: *mut u8,                 // +0x0C
    copy_data: u8,                 // +0x10
    _pad: [u8; 3],
    stack_data: [u8; 256],         // +0x14
}

fn env_flag(name: &str) -> bool {
    std::env::var(name).map(|v| v == "1" || v.eq_ignore_ascii_case("true")).unwrap_or(false)
}

fn rpc_index() -> usize {
    static IDX: OnceCell<usize> = OnceCell::new();
    *IDX.get_or_init(|| {
        std::env::var("WZ_RPC_INDEX")
            .ok()
            .and_then(|v| v.trim().parse::<usize>().ok())
            .unwrap_or(VT_RPC_BS_DEFAULT)
    })
}

fn settle_ms() -> u64 {
    static MS: OnceCell<u64> = OnceCell::new();
    *MS.get_or_init(|| {
        std::env::var("WZ_NET_SETTLE_MS")
            .ok()
            .and_then(|v| v.trim().parse::<u64>().ok())
            .unwrap_or(DEFAULT_SETTLE_MS)
    })
}

fn disabled() -> bool {
    static D: OnceCell<bool> = OnceCell::new();
    *D.get_or_init(|| {
        // The launcher-auth beacon calls into samp.dll's RakClient RPC from the
        // D3D9 Present hook. That call is fragile (it can hang/crash the game) and
        // conflicts with omp-cef. It is also unnecessary on localhost, where the
        // server bypasses launcher-auth. So the beacon is OFF by default and must
        // be explicitly enabled for production anti-cheat with WZ_NET_ENABLE=1.
        // WZ_NET_DISABLE=1 still forces it off even if WZ_NET_ENABLE is set.
        if env_flag("WZ_NET_DISABLE") {
            return true;
        }
        !env_flag("WZ_NET_ENABLE")
    })
}

fn player_name() -> Option<&'static str> {
    static NAME: OnceCell<Option<String>> = OnceCell::new();
    NAME.get_or_init(|| {
        let args: Vec<String> = std::env::args().collect();
        let mut it = args.iter();
        while let Some(arg) = it.next() {
            if arg == "-n" {
                return it.next().cloned();
            }
        }
        None
    })
    .as_deref()
}

fn unix_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

fn build_payload(name: &str) -> Vec<u8> {
    let window = unix_secs() / WZ_AUTH_WINDOW_SECS;
    let msg = format!("{}|{}|{}", WZ_AUTH_PROTO, name, window);

    let mut hasher = Sha256::new();
    hasher.update(msg.as_bytes());
    hasher.update(WZ_AUTH_SECRET.as_bytes());
    let tag = hex::encode(hasher.finalize());
    let tag_bytes = tag.as_bytes();

    let mut out = Vec::with_capacity(2 + tag_bytes.len());
    out.push(WZ_AUTH_VERSION);
    out.push(tag_bytes.len() as u8);
    out.extend_from_slice(tag_bytes);
    out
}

pub(crate) unsafe fn samp_base() -> usize {
    let cached = SAMP_BASE.load(Ordering::Relaxed);
    if cached != 0 {
        return cached;
    }
    let base = match GetModuleHandleW(w!("samp.dll")) {
        Ok(h) => h.0 as usize,
        Err(_) => 0,
    };
    SAMP_BASE.store(base, Ordering::Relaxed);
    base
}

/// PE AddressOfEntryPoint (RVA) of the loaded samp.dll.
unsafe fn samp_entry_rva(base: usize) -> u32 {
    let e_lfanew = *((base + 0x3C) as *const u32) as usize; // IMAGE_DOS_HEADER.e_lfanew
    *((base + e_lfanew + 0x28) as *const u32) // IMAGE_OPTIONAL_HEADER.AddressOfEntryPoint
}

/// True only if the loaded samp.dll is the exact 0.3.DL-R1 build the offsets target.
/// Cached, and logs the real entry point once so a different build can be mapped.
pub(crate) fn samp_supported(base: usize) -> bool {
    static OK: OnceCell<bool> = OnceCell::new();
    *OK.get_or_init(|| {
        let ep = unsafe { samp_entry_rva(base) };
        let ok = ep == SAMP_EP_V03DLR1;
        log::write(&format!(
            "auth: samp.dll base={:#x} entry_rva={:#x} supported={}",
            base, ep, ok
        ));
        if !ok {
            log::write("auth: unsupported samp.dll build, beacon disabled (offsets would crash)");
        }
        ok
    })
}

pub(crate) unsafe fn rakclient_interface() -> Option<*mut c_void> {
    let base = samp_base();
    if base == 0 {
        return None;
    }
    let samp_info = *((base + OFF_SAMP_INFO) as *const usize);
    if samp_info == 0 {
        return None;
    }
    let ri = *((samp_info + OFF_RAKCLIENT_INTERFACE) as *const usize);
    if ri == 0 {
        return None;
    }
    Some(ri as *mut c_void)
}

pub(crate) unsafe fn vtable_entry(obj: *mut c_void, index: usize) -> usize {
    let vtable = *(obj as *const *const usize);
    *vtable.add(index)
}

/// One-time dump of the resolved pointers / vtable function offsets so the exact
/// call site can be verified against samp.dll without symbols.
unsafe fn log_diagnostics(ri: *mut c_void) {
    if LOG_DIAG.swap(true, Ordering::Relaxed) {
        return;
    }
    let base = samp_base();
    let vtable = *(ri as *const *const usize);
    let off = |idx: usize| -> i64 { (*vtable.add(idx)) as i64 - base as i64 };
    log::write(&format!(
        "auth: diag base={:#x} interface={:#x} vtable={:#x}",
        base, ri as usize, vtable as usize
    ));
    log::write(&format!(
        "auth: diag vfn[18]=+{:#x} vfn[25]=+{:#x} (rpc_index={})",
        off(VT_IS_CONNECTED), off(25), rpc_index()
    ));
}

pub(crate) unsafe fn is_connected(ri: *mut c_void) -> bool {
    let f: IsConnectedFn = std::mem::transmute(vtable_entry(ri, VT_IS_CONNECTED));
    f(ri)
}

unsafe fn send_rpc(ri: *mut c_void, rpc_id: i32, payload: &[u8]) -> bool {
    // Wrap our payload in a RakNet::BitStream (no copy, read-only). The RPC reads
    // numberOfBitsUsed bits from `data`; it never frees it (copyData = 0), so
    // pointing at the caller-owned payload is safe for the duration of the call.
    let bits = (payload.len() * 8) as i32;
    let mut bs = RakBitStream {
        number_of_bits_used: bits,
        number_of_bits_allocated: bits,
        read_offset: 0,
        data: payload.as_ptr() as *mut u8,
        copy_data: 0,
        _pad: [0; 3],
        stack_data: [0; 256],
    };

    let f: RpcBsFn = std::mem::transmute(vtable_entry(ri, rpc_index()));
    f(
        ri,
        &rpc_id,
        &mut bs as *mut RakBitStream as *mut c_void,
        HIGH_PRIORITY,
        RELIABLE_ORDERED,
        0,
        0,
    )
}

/// Sends a game RPC (gameplay messages such as the weapon cycle request) on the
/// connected RakClient. False when SA-MP is not connected or networking is off.
pub(crate) unsafe fn send_game_rpc(rpc_id: i32, payload: &[u8]) -> bool {
    if disabled() {
        return false;
    }
    let Some(ri) = rakclient_interface() else {
        return false;
    };
    is_connected(ri) && send_rpc(ri, rpc_id, payload)
}

/// Reset sticky handshake flags so RPC 222/223 can run again after a SA-MP
/// reconnect (server restart while GTA stays open). Mirrors omp-cef #31
/// ResetSession on connection loss.
fn reset_handshake_for_reconnect() {
    DONE.store(false, Ordering::Relaxed);
    CEF_READY_SENT.store(false, Ordering::Relaxed);
    ATTEMPTS.store(0, Ordering::Relaxed);
    LAST_ATTEMPT_MS.store(0, Ordering::Relaxed);
    CONNECTED_AT_MS.store(0, Ordering::Relaxed);
    log::write("auth: connection lost, handshake armed for reconnect");
    crate::d3d9::arm_cef_ready_resend();
}

fn had_active_handshake_session() -> bool {
    DONE.load(Ordering::Relaxed)
        || CEF_READY_SENT.load(Ordering::Relaxed)
        || ATTEMPTS.load(Ordering::Relaxed) > 0
        || CONNECTED_AT_MS.load(Ordering::Relaxed) != 0
}

/// Called once per frame from the Present hook. Cheap and self-throttled.
/// Connection checks run even when DONE so a server restart / auto-reconnect
/// can re-arm the beacon (omp-cef #31 style).
pub fn tick() {
    if disabled() {
        return;
    }

    unsafe {
        let base = samp_base();
        if base == 0 {
            return; // samp.dll not loaded yet
        }
        if !samp_supported(base) {
            DONE.store(true, Ordering::Relaxed); // wrong build: never call into it
            return;
        }

        let Some(ri) = rakclient_interface() else {
            if !LOG_WAITING.swap(true, Ordering::Relaxed) {
                log::write("auth: waiting for rakclient interface");
            }
            return;
        };

        log_diagnostics(ri);

        // Log only the first call/result to avoid per-frame spam, while still
        // pinpointing a crash inside IsConnected (the line stays as the last entry).
        if !LOG_ISCONN_CALL.swap(true, Ordering::Relaxed) {
            log::write("auth: calling IsConnected (first time)");
        }
        let connected = is_connected(ri);
        if !LOG_ISCONN_OK.swap(true, Ordering::Relaxed) {
            log::write(&format!("auth: IsConnected first result -> {}", connected));
        }

        if !connected {
            if had_active_handshake_session() {
                reset_handshake_for_reconnect();
            } else {
                CONNECTED_AT_MS.store(0, Ordering::Relaxed);
            }
            return;
        }

        // Already verified for this connection; wait for disconnect to re-arm.
        if DONE.load(Ordering::Relaxed) {
            return;
        }
        if ATTEMPTS.load(Ordering::Relaxed) >= MAX_ATTEMPTS {
            DONE.store(true, Ordering::Relaxed);
            return;
        }

        let Some(name) = player_name() else {
            if !LOG_NO_NAME.swap(true, Ordering::Relaxed) {
                log::write("auth: no -n name in command line; cannot authenticate");
            }
            DONE.store(true, Ordering::Relaxed);
            return;
        };

        let now = now_ms();

        // Let the connection settle before the first send.
        let connected_at = CONNECTED_AT_MS.load(Ordering::Relaxed);
        if connected_at == 0 {
            CONNECTED_AT_MS.store(now, Ordering::Relaxed);
            log::write(&format!("auth: connected, settling {}ms before send", settle_ms()));
            return;
        }
        if now.saturating_sub(connected_at) < settle_ms() {
            return;
        }

        let last = LAST_ATTEMPT_MS.load(Ordering::Relaxed);
        if last != 0 && now.saturating_sub(last) < ATTEMPT_INTERVAL_MS {
            return;
        }

        let payload = build_payload(name);
        log::write(&format!(
            "auth: calling RPC index={} bytes={}",
            rpc_index(),
            payload.len()
        ));
        let ok = send_rpc(ri, WZ_AUTH_RPC_ID, &payload);
        LAST_ATTEMPT_MS.store(now, Ordering::Relaxed);
        let attempt = ATTEMPTS.fetch_add(1, Ordering::Relaxed) + 1;
        log::write(&format!("auth: RPC returned ok={} (attempt {})", ok, attempt));
        if ok {
            DONE.store(true, Ordering::Relaxed);
            log::write("auth: beacon done, present hook can release");
        }
    }
}

/// True when the launcher-auth beacon no longer needs the Present hook.
pub fn idle() -> bool {
    disabled() || DONE.load(Ordering::Relaxed)
}

/// True when the network beacon is fully disabled (WZ_NET_DISABLE=1). In that
/// mode we never call into samp.dll's RakNet at all: no auth RPC, no cef-ready
/// RPC. Used for localhost testing where the server bypasses launcher-auth and
/// opens CEF via its own fallback timer.
pub fn beacon_disabled() -> bool {
    disabled()
}

/// Tell the server warzone-client released its D3D9 Present hook (safe for omp-cef).
/// Returns true once the RPC has been sent successfully (or was already sent).
pub fn send_cef_ready_rpc() -> bool {
    if CEF_READY_SENT.load(Ordering::Relaxed) {
        return true;
    }

    unsafe {
        let Some(ri) = rakclient_interface() else {
            log::write("cef-ready: waiting for rakclient");
            return false;
        };
        if !is_connected(ri) {
            log::write("cef-ready: not connected yet");
            return false;
        }

        let payload = [WZ_CEF_READY_VERSION];
        log::write("cef-ready: sending rpc");
        let ok = send_rpc(ri, WZ_CEF_READY_RPC_ID, &payload);
        log::write(&format!("cef-ready: rpc ok={}", ok));
        if ok {
            CEF_READY_SENT.store(true, Ordering::Relaxed);
        }
        ok
    }
}
