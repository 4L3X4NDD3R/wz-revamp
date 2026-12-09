//! Server-driven game UI control (server -> client channel).
//!
//! The server talks to warzone.asi through a custom RakNet RPC registered on
//! samp.dll's RakClient (WZ-UI v1):
//!   rpc id  : WZ_UI_RPC_ID (224)
//!   payload : u8 version (= 1), u8 command, u8 argument
//!   commands: 1 = chat visibility (argument 0 = hide, 1 = show)
//!             2 = held weapon models to hide (argument = count, then count x u16 LE;
//!                 count 0 clears the list). See weapons.rs.
//!             3 = local weapon stats (see weapon_stats::parse; base 0 restores).
//!             4 = extra weapons per GTA slot, 13 bytes (see weapon_switch.rs).
//!             5 = custom vehicle models (see vehicles::parse).
//!             6 = handling.cfg line for a custom model (see vehicle_handling.rs).
//!             7 = SA-MP client command typed in the WZ chat (see client_cmd.rs).
//!             8 = WZ chat on/off: forward SA-MP's own chat lines (see chat_forward.rs).
//!             9 = local player spawned (argument 1) or not (0: login, dead, spectating).
//!                 Published as the process environment variable WZ_PLAYER_SPAWNED
//!                 ("1"/"0") so client mods can read it (MoonLoader scripts through
//!                 kernel32 GetEnvironmentVariableA). "0" until the server says
//!                 otherwise and again whenever the connection drops.
//!            10 = HUD icons of custom weapons: u8 count, count x (u8 base, u32 TXD
//!                 CRC32); bases not listed keep GTA's icon (see weapon_icons.rs).
//!            11 = skins whose wearers have a custom clan parachute: u8 count, count x
//!                 u16 LE skin id (see parachute.rs).
//!            12 = the server draws the WZ HUD (argument 1) or not (0): hides GTA's own
//!                 HUD and reports the magazine back (see hud_native.rs).
//!            13 = flight HUD for the local pilot: 0 off, 1 plane, 2 helicopter: boresight W
//!                 and flight path marker drawn natively (see flight_hud.rs).
//!
//! Chat during login: the login screen is a CEF terminal and SA-MP's own chat
//! ("Connecting to ...", join messages) draws over it. We hide the chat as soon
//! as SA-MP creates it and show it again when the server says the player logged
//! in. Fallbacks so nobody is left without chat: show it again if the connection
//! does not come up, after a timeout, or when the connection drops.
//!
//! Everything here runs from the Present hook (game main thread), like net.rs.
//! samp.dll offsets are for 0.3.DL-R1 only and are guarded by samp_supported().

use crate::{chat_forward, client_cmd, flight_hud, hud_native, log, net, parachute, vehicle_handling, vehicles, weapon_icons, weapon_stats, weapon_switch, weapons};
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU64, AtomicUsize, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

const WZ_UI_RPC_ID: i32 = 224;
const WZ_UI_VERSION: u8 = 1;
const CMD_CHAT_VISIBLE: u8 = 1;
const CMD_HIDE_WEAPON_MODELS: u8 = 2;
const CMD_WEAPON_STATS: u8 = 3;
const CMD_WEAPON_EXTRAS: u8 = 4;
const CMD_CUSTOM_VEHICLES: u8 = 5;
const CMD_VEHICLE_HANDLING: u8 = 6;
const CMD_CLIENT_COMMAND: u8 = 7;
const CMD_CHAT_FORWARD: u8 = 8;
const CMD_PLAYER_SPAWNED: u8 = 9;
const CMD_WEAPON_ICON: u8 = 10;
const CMD_PARACHUTE_SKINS: u8 = 11;
const CMD_WZ_HUD: u8 = 12;
const CMD_FLIGHT_HUD: u8 = 13;

const ENV_PLAYER_SPAWNED: &str = "WZ_PLAYER_SPAWNED";

// samp.dll 0.3.DL-R1: CChat* global (next to CInput* at +0x2ACA14 and
// CNetGame* at +0x2ACA24, same layout as 0.3.7).
const OFF_CHAT: usize = 0x2ac_a10;
// CChat fields: +0x0 m_nPageSize, +0x4 m_szLastMessage, +0x8 m_nMode.
const CHAT_PAGE_SIZE: usize = 0x0;
const CHAT_LAST_MESSAGE: usize = 0x4;
const CHAT_MODE: usize = 0x8;
const CHAT_MODE_OFF: i32 = 0;
const CHAT_MODE_MAX: i32 = 2;

// RakClientInterface::RegisterAsRemoteProcedureCall(int* uniqueID, void (*)(RPCParameters*)).
// samp.dll registers its ~150 RPCs through [vtable+0x58] and unregisters them
// through [vtable+0x60] (indices 22 / 24).
const VT_REGISTER_RPC: usize = 22;

/// Give up waiting for the connection and show the chat (so "server did not
/// respond" style messages are visible).
const CONNECT_GRACE_MS: u64 = 20_000;
/// Show the chat if the server never sends the "logged in" signal.
const LOGIN_TIMEOUT_MS: u64 = 180_000;

#[repr(C)]
struct RpcParameters {
    input: *const u8,
    number_of_bits: u32,
    // sender / recipient / replyToSender follow; not used.
}

type RegisterRpcFn = unsafe extern "thiscall" fn(
    *mut c_void,                                   // this (RakClientInterface*)
    *const i32,                                    // uniqueID
    unsafe extern "C" fn(*mut RpcParameters),      // handler
);

// RakNet keeps the pointer to the id, so it must live forever.
static RPC_ID: i32 = WZ_UI_RPC_ID;

static REGISTERED_ON: AtomicUsize = AtomicUsize::new(0);
static LOGGED_CHAT: AtomicBool = AtomicBool::new(false);

/// -1 = nothing pending, 0 = hide, 1 = show (set by the RPC handler).
static PENDING_CHAT: AtomicI32 = AtomicI32::new(-1);

/// Chat mode the player had before we hid it (-1 = not hidden by us).
static SAVED_MODE: AtomicI32 = AtomicI32::new(-1);
/// Hide once as soon as SA-MP creates the chat (before "Connecting to ...").
static ARMED: AtomicBool = AtomicBool::new(true);
static HIDDEN_AT_MS: AtomicU64 = AtomicU64::new(0);
static WAS_CONNECTED: AtomicBool = AtomicBool::new(false);
static CONNECTED_AT_MS: AtomicU64 = AtomicU64::new(0);

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

unsafe extern "C" fn on_wz_ui_rpc(params: *mut RpcParameters) {
    if params.is_null() {
        return;
    }
    let p = &*params;
    let len = (p.number_of_bits as usize + 7) / 8;
    if p.input.is_null() || len < 3 {
        log::write(&format!("ui: rpc {} too short ({} bytes)", WZ_UI_RPC_ID, len));
        return;
    }
    let data = std::slice::from_raw_parts(p.input, len);
    if data[0] != WZ_UI_VERSION {
        log::write(&format!("ui: rpc version {} not supported", data[0]));
        return;
    }
    match data[1] {
        CMD_CHAT_VISIBLE => {
            let show = data[2] != 0;
            log::write(&format!("ui: server asks chat {}", if show { "show" } else { "hide" }));
            PENDING_CHAT.store(show as i32, Ordering::SeqCst);
        }
        CMD_HIDE_WEAPON_MODELS => {
            // u8 count, then count x u16 (little endian) model ids.
            let count = (data[2] as usize).min(weapons::MAX_HIDDEN);
            let models: Vec<i32> = data[3..]
                .chunks_exact(2)
                .take(count)
                .map(|b| u16::from_le_bytes([b[0], b[1]]) as i32)
                .collect();
            weapons::set_hidden(&models);
        }
        CMD_WEAPON_STATS => match weapon_stats::parse(&data[2..]) {
            Some(stats) => weapon_stats::queue(stats),
            None => log::write("ui: weapon stats payload too short"),
        },
        CMD_WEAPON_EXTRAS => weapon_switch::set_extras(&data[2..]),
        CMD_CUSTOM_VEHICLES => match vehicles::parse(&data[2..]) {
            Some(list) => vehicles::queue(list),
            None => log::write("ui: custom vehicle list malformed"),
        },
        CMD_VEHICLE_HANDLING => vehicle_handling::queue(&data[2..]),
        CMD_CLIENT_COMMAND => client_cmd::queue(&data[2..]),
        CMD_CHAT_FORWARD => chat_forward::set_enabled(data[2] != 0),
        CMD_PLAYER_SPAWNED => set_player_spawned(data[2] != 0, "server"),
        CMD_WEAPON_ICON => match weapon_icons::parse(&data[2..]) {
            Some(table) => weapon_icons::queue(table),
            None => log::write("ui: weapon icon payload too short"),
        },
        CMD_PARACHUTE_SKINS => parachute::set_skins(&data[2..]),
        CMD_WZ_HUD => hud_native::set_enabled(data[2] != 0),
        CMD_FLIGHT_HUD => flight_hud::set_enabled(data[2]),
        other => log::write(&format!("ui: unknown command {}", other)),
    }
}

static PLAYER_SPAWNED: AtomicI32 = AtomicI32::new(-1);

fn set_player_spawned(spawned: bool, reason: &str) {
    if PLAYER_SPAWNED.swap(spawned as i32, Ordering::Relaxed) == spawned as i32 {
        return;
    }
    std::env::set_var(ENV_PLAYER_SPAWNED, if spawned { "1" } else { "0" });
    log::write(&format!("ui: player {} ({})", if spawned { "spawned" } else { "not spawned" }, reason));
}

unsafe fn chat_ptr(base: usize) -> Option<usize> {
    let chat = *((base + OFF_CHAT) as *const usize);
    (chat != 0).then_some(chat)
}

unsafe fn chat_mode(chat: usize) -> i32 {
    *((chat + CHAT_MODE) as *const i32)
}

unsafe fn set_chat_mode(chat: usize, mode: i32) {
    *((chat + CHAT_MODE) as *mut i32) = mode;
}

/// One-time dump so the CChat offsets can be checked in the log: page size should
/// be a small number (10 by default), mode 0..2, last message readable text.
unsafe fn log_chat_once(chat: usize) {
    if LOGGED_CHAT.swap(true, Ordering::Relaxed) {
        return;
    }
    let page = *((chat + CHAT_PAGE_SIZE) as *const i32);
    let mode = chat_mode(chat);
    let msg_ptr = *((chat + CHAT_LAST_MESSAGE) as *const usize);
    let msg = if msg_ptr == 0 {
        String::from("<null>")
    } else {
        let bytes = std::slice::from_raw_parts(msg_ptr as *const u8, 144);
        let end = bytes.iter().position(|&b| b == 0).unwrap_or(bytes.len());
        String::from_utf8_lossy(&bytes[..end]).into_owned()
    };
    log::write(&format!(
        "ui: chat at {:#x} page={} mode={} last=\"{}\"",
        chat, page, mode, msg
    ));
}

unsafe fn hide_chat(chat: usize, reason: &str) {
    if SAVED_MODE.load(Ordering::Relaxed) >= 0 {
        return;
    }
    let mode = chat_mode(chat);
    if !(0..=CHAT_MODE_MAX).contains(&mode) {
        log::write(&format!("ui: unexpected chat mode {}, not touching it", mode));
        return;
    }
    SAVED_MODE.store(mode, Ordering::Relaxed);
    HIDDEN_AT_MS.store(now_ms(), Ordering::Relaxed);
    set_chat_mode(chat, CHAT_MODE_OFF);
    log::write(&format!("ui: chat hidden ({}), saved mode {}", reason, mode));
}

unsafe fn show_chat(chat: usize, reason: &str) {
    let saved = SAVED_MODE.swap(-1, Ordering::Relaxed);
    if saved < 0 {
        return;
    }
    // Only restore if nobody (F7) changed it meanwhile.
    if chat_mode(chat) == CHAT_MODE_OFF {
        set_chat_mode(chat, saved);
    }
    log::write(&format!("ui: chat shown ({}), mode {}", reason, saved));
}

unsafe fn register_rpc(ri: *mut c_void) {
    if REGISTERED_ON.load(Ordering::Relaxed) == ri as usize {
        return;
    }
    let f: RegisterRpcFn = std::mem::transmute(net::vtable_entry(ri, VT_REGISTER_RPC));
    f(ri, &RPC_ID, on_wz_ui_rpc);
    REGISTERED_ON.store(ri as usize, Ordering::Relaxed);
    log::write(&format!("ui: registered rpc {} on {:#x}", WZ_UI_RPC_ID, ri as usize));
}

/// Called once per frame from the Present hook.
pub fn tick() {
    unsafe {
        let base = net::samp_base();
        if base == 0 || !net::samp_supported(base) {
            return;
        }
        let Some(chat) = chat_ptr(base) else {
            return;
        };
        log_chat_once(chat);

        let now = now_ms();

        // Hide as soon as the chat exists, before "Connecting to ..." shows up.
        if ARMED.swap(false, Ordering::Relaxed) {
            hide_chat(chat, "login");
            set_player_spawned(false, "login");
        }

        let Some(ri) = net::rakclient_interface() else {
            return;
        };
        register_rpc(ri);

        match PENDING_CHAT.swap(-1, Ordering::SeqCst) {
            1 => show_chat(chat, "server"),
            0 => hide_chat(chat, "server"),
            _ => {}
        }

        // Every new connection is a new login screen: hide on connect, show on
        // drop (so reconnect messages are visible).
        let connected = net::is_connected(ri);
        let was = WAS_CONNECTED.swap(connected, Ordering::Relaxed);
        if connected && !was {
            CONNECTED_AT_MS.store(now, Ordering::Relaxed);
            set_player_spawned(false, "connected");
            hide_chat(chat, "connected");
        }
        if !connected && was {
            hud_native::reset();
            flight_hud::reset();
            set_player_spawned(false, "disconnected");
            show_chat(chat, "disconnected");
            return;
        }

        if SAVED_MODE.load(Ordering::Relaxed) < 0 {
            return;
        }
        let hidden_at = HIDDEN_AT_MS.load(Ordering::Relaxed);
        if !connected && now.saturating_sub(hidden_at) > CONNECT_GRACE_MS {
            show_chat(chat, "not connected");
        } else if connected
            && now.saturating_sub(CONNECTED_AT_MS.load(Ordering::Relaxed)) > LOGIN_TIMEOUT_MS
        {
            show_chat(chat, "timeout");
        }
    }
}
