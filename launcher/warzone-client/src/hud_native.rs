//! WZ HUD support in the client (server -> client: WZ-UI command 12).
//!
//! While the server draws its own HUD in the CEF UI (hud_cef.pwn):
//!   * GTA's native HUD (clock, money, health / armour / breath bars, weapon icon and
//!     ammo) is switched off with the game's own "HUD mode" setting,
//!     FrontEndMenuManager.m_bHudOn (byte at 0xBA6769). CHud::Draw only calls the
//!     clock / money function (0x58EAF0) and the weapon one (0x58D9A0) when it is set
//!     (`mov al,[0xBA6769]; test al,al; jz skip` at 0x58FBC4). The radar is drawn by
//!     another call and stays. The previous value is saved and restored when the HUD
//!     goes off or the connection drops;
//!   * the magazine of the weapon in hand (the server only knows the total ammo) is
//!     reported back with RPC WZ_HUD_CLIP_RPC_ID: u8 version (1), u8 weapon, u16 LE
//!     rounds loaded, whenever it changes (at most every 50 ms).
//! Both are inert until the server asks.

use crate::{log, net, weapon_stats};
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

const MENU_HUD_ON: usize = 0xBA_6769;
pub(crate) const WZ_HUD_CLIP_RPC_ID: i32 = 229;
const WZ_HUD_CLIP_VERSION: u8 = 1;
const MIN_REPORT_GAP_MS: u64 = 50;

/// What the server asked for.
static WANT: AtomicBool = AtomicBool::new(false);
/// The game's own value before we switched it off (-1 = not touched).
static SAVED: AtomicI32 = AtomicI32::new(-1);
static LAST_SENT: AtomicU64 = AtomicU64::new(0);
static LAST_KEY: AtomicI32 = AtomicI32::new(i32::MIN);

fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

/// WZ-UI command 12.
pub(crate) fn set_enabled(on: bool) {
    if WANT.swap(on, Ordering::Relaxed) != on {
        log::write(&format!("hud: server asks the WZ HUD {}", if on { "on" } else { "off" }));
    }
    LAST_KEY.store(i32::MIN, Ordering::Relaxed);
}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    unsafe {
        let hud_on = MENU_HUD_ON as *mut u8;
        if WANT.load(Ordering::Relaxed) {
            if SAVED.load(Ordering::Relaxed) < 0 {
                SAVED.store(*hud_on as i32, Ordering::Relaxed);
            }
            // The options menu writes it back when it closes: keep it off.
            if *hud_on != 0 {
                *hud_on = 0;
            }
            report_clip();
        } else {
            let saved = SAVED.swap(-1, Ordering::Relaxed);
            if saved >= 0 {
                *hud_on = saved as u8;
            }
        }
    }
}

unsafe fn report_clip() {
    let Some((weapon, clip)) = weapon_stats::local_weapon_clip() else {
        return;
    };
    let key = (weapon << 16) | (clip & 0xFFFF);
    if LAST_KEY.load(Ordering::Relaxed) == key {
        return;
    }
    let now = now_ms();
    if now.saturating_sub(LAST_SENT.load(Ordering::Relaxed)) < MIN_REPORT_GAP_MS {
        return;
    }
    let payload = [WZ_HUD_CLIP_VERSION, weapon as u8, (clip & 0xFF) as u8, ((clip >> 8) & 0xFF) as u8];
    if net::send_game_rpc(WZ_HUD_CLIP_RPC_ID, &payload) {
        LAST_KEY.store(key, Ordering::Relaxed);
        LAST_SENT.store(now, Ordering::Relaxed);
    }
}

/// The connection dropped or the player logged out: give GTA's HUD back.
pub(crate) fn reset() {
    WANT.store(false, Ordering::Relaxed);
    LAST_KEY.store(i32::MIN, Ordering::Relaxed);
}
