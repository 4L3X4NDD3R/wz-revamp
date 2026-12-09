//! Per-variant weapon stats and dynamic spread for the LOCAL player (server-driven).
//!
//! Clip size, fire rate and spread are decided by the shooter's game (the others
//! only receive the shots), so while the local player holds a custom variant the
//! server sends its stats (WZ-UI command 3) and we rewrite GTA's weapon table for
//! that base weapon in this process only. Sending base 0 restores the originals.
//!
//! GTA keeps one CWeaponInfo (0x70 bytes) per weapon and skill level in the array
//! at 0xC8AAB8 (gta_sa.exe 1.0 US). Nothing is assumed blindly: the entry of the
//! base weapon must carry the model id the server says (e.g. 356 for the M4), and
//! every skill entry is found by matching model and slot. If that check fails we
//! log it and touch nothing.
//!
//! Dynamic spread ("bloom"): GTA sizes both the crosshair and the bullet spread
//! from the weapon accuracy. Each frame we write accuracy / (1 + bloom), where
//! bloom grows with every shot and while moving and falls back over time.

use crate::{log, net, weapon_switch};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::Mutex;
use std::time::Instant;

const WEAPON_INFO: usize = 0xC8_AAB8;
const WEAPON_INFO_SIZE: usize = 0x70;
const WEAPON_INFO_COUNT: usize = 80;
const WI_MODEL: usize = 0x0C;
const WI_SLOT: usize = 0x14;
const WI_CLIP: usize = 0x20; // u16
const WI_ACCURACY: usize = 0x38;
// Fire loop (seconds): start, end, fire; then the second loop (crouched/alt anim).
const WI_LOOPS: [(usize, usize, usize); 2] = [(0x40, 0x44, 0x48), (0x4C, 0x50, 0x54)];

// Local player: CWorld::Players[0].m_pPed.
const LOCAL_PED: usize = 0xB7_CD98;
// CPed fields (confirmed in CPed::AddWeaponModel: movsx [esi+718h], imul 1Ch, [esi+5A0h]).
const PED_ACTIVE_SLOT: usize = 0x718;
const PED_WEAPONS: usize = 0x5A0;
const WEAPON_SIZE: usize = 0x1C;
const WEAPON_TYPE: usize = 0x00;
const WEAPON_AMMO_IN_CLIP: usize = 0x08;
// CPhysical::m_vecMoveSpeed.
const PHYS_MOVE_SPEED: usize = 0x44;

#[derive(Clone, Copy, Debug)]
pub(crate) struct Stats {
    pub base: i32,
    pub model: i32,
    pub clip: u16,        // 0 = keep
    pub fire_rate: f32,   // 1.0 = same; 1.25 = 25% faster
    pub accuracy: f32,    // 1.0 = same; higher = tighter
    pub bloom_shot: f32,  // added per shot
    pub bloom_move: f32,  // minimum while moving
    pub bloom_max: f32,
    pub bloom_recover: f32, // per second
}

struct Patched {
    addr: usize,
    original: [u8; WEAPON_INFO_SIZE],
    accuracy: f32, // accuracy after the variant multiplier, before bloom
}

struct Active {
    stats: Stats,
    entries: Vec<Patched>,
    bloom: f32,
    last_clip: i32,
    last_tick: Instant,
}

/// Some(Some) = apply, Some(None) = restore. Set by the RPC, consumed by tick().
static PENDING: Mutex<Option<Option<Stats>>> = Mutex::new(None);
static ACTIVE: Mutex<Option<Active>> = Mutex::new(None);

/// Called from the WZ-UI RPC handler (game main thread, inside SA-MP's network
/// processing). Applied right away, not on the next frame: the server sends the
/// stats just before giving the weapon, and SA-MP handles that give in this same
/// pass, so GTA must already see the variant's clip size when it loads the magazine.
pub(crate) fn queue(stats: Option<Stats>) {
    log::write(&format!("weapon_stats: server sent {:?}", stats));
    if let Ok(mut p) = PENDING.lock() {
        *p = Some(stats);
    }
    apply_pending();
}

fn apply_pending() {
    let pending = PENDING.lock().ok().and_then(|mut p| p.take());
    let Some(next) = pending else {
        return;
    };
    let Ok(mut active) = ACTIVE.lock() else {
        return;
    };
    unsafe {
        if let Some(old) = active.take() {
            restore(&old);
        }
        *active = next.and_then(|s| apply(s));
    }
    STATS_GEN.fetch_add(1, Ordering::Relaxed);
}

/// WZ-UI command 3 payload after the command byte:
/// u8 base, u16 model, u16 clip, then u16 x6 in thousandths: fire_rate, accuracy,
/// bloom_shot, bloom_move, bloom_max, bloom_recover. All little endian. base 0 = restore.
pub(crate) fn parse(data: &[u8]) -> Option<Option<Stats>> {
    let base = *data.first()? as i32;
    if base == 0 {
        return Some(None);
    }
    if data.len() < 1 + 2 + 2 + 12 {
        return None;
    }
    let u16_at = |i: usize| u16::from_le_bytes([data[i], data[i + 1]]);
    let milli = |i: usize| u16_at(i) as f32 / 1000.0;
    Some(Some(Stats {
        base,
        model: u16_at(1) as i32,
        clip: u16_at(3),
        fire_rate: milli(5).clamp(0.25, 4.0),
        accuracy: milli(7).clamp(0.1, 10.0),
        bloom_shot: milli(9).clamp(0.0, 5.0),
        bloom_move: milli(11).clamp(0.0, 5.0),
        bloom_max: milli(13).clamp(0.0, 10.0),
        bloom_recover: milli(15).clamp(0.0, 50.0),
    }))
}

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

unsafe fn wr<T: Copy>(addr: usize, v: T) {
    std::ptr::write_unaligned(addr as *mut T, v)
}

unsafe fn restore(active: &Active) {
    for e in &active.entries {
        std::ptr::copy_nonoverlapping(e.original.as_ptr(), e.addr as *mut u8, WEAPON_INFO_SIZE);
    }
    log::write(&format!(
        "weapon_stats: restored {} entries of weapon {}",
        active.entries.len(),
        active.stats.base
    ));
}

unsafe fn apply(stats: Stats) -> Option<Active> {
    if !(1..WEAPON_INFO_COUNT as i32).contains(&stats.base) {
        return None;
    }
    let std_entry = WEAPON_INFO + stats.base as usize * WEAPON_INFO_SIZE;
    let model: i32 = rd(std_entry + WI_MODEL);
    let slot: i32 = rd(std_entry + WI_SLOT);
    if model != stats.model || !(0..13).contains(&slot) {
        log::write(&format!(
            "weapon_stats: weapon {} entry has model {} slot {} (expected model {}), not patching",
            stats.base, model, slot, stats.model
        ));
        return None;
    }

    let mut entries = Vec::new();
    for i in 0..WEAPON_INFO_COUNT {
        let addr = WEAPON_INFO + i * WEAPON_INFO_SIZE;
        if rd::<i32>(addr + WI_MODEL) != model || rd::<i32>(addr + WI_SLOT) != slot {
            continue;
        }
        let mut original = [0u8; WEAPON_INFO_SIZE];
        std::ptr::copy_nonoverlapping(addr as *const u8, original.as_mut_ptr(), WEAPON_INFO_SIZE);

        if stats.clip > 0 {
            wr::<u16>(addr + WI_CLIP, stats.clip);
        }
        if (stats.fire_rate - 1.0).abs() > 0.001 {
            for (s, e, f) in WI_LOOPS {
                let (start, end, fire): (f32, f32, f32) = (rd(addr + s), rd(addr + e), rd(addr + f));
                if end > start && fire >= start && fire <= end {
                    wr(addr + e, start + (end - start) / stats.fire_rate);
                    wr(addr + f, start + (fire - start) / stats.fire_rate);
                }
            }
        }
        let acc: f32 = rd(addr + WI_ACCURACY);
        let accuracy = if acc.is_finite() && acc > 0.0 { acc * stats.accuracy } else { acc };
        wr(addr + WI_ACCURACY, accuracy);
        entries.push(Patched { addr, original, accuracy });
    }

    log::write(&format!(
        "weapon_stats: weapon {} (model {}) patched in {} entries",
        stats.base,
        model,
        entries.len()
    ));
    Some(Active { stats, entries, bloom: 0.0, last_clip: -1, last_tick: Instant::now() })
}

/// Local ped's active weapon: (type, ammo in clip, move speed). None if not in game yet.
unsafe fn local_weapon() -> Option<(i32, i32, f32)> {
    let ped: usize = rd(LOCAL_PED);
    if ped == 0 {
        return None;
    }
    let slot = rd::<i8>(ped + PED_ACTIVE_SLOT) as i32;
    if !(0..13).contains(&slot) {
        return None;
    }
    let weapon = ped + PED_WEAPONS + slot as usize * WEAPON_SIZE;
    let v: [f32; 3] = rd(ped + PHYS_MOVE_SPEED);
    let speed = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt();
    let speed = if speed.is_finite() && speed < 50.0 { speed } else { 0.0 };
    Some((rd(weapon + WEAPON_TYPE), rd(weapon + WEAPON_AMMO_IN_CLIP), speed))
}

/// (weapon type, rounds loaded) of the local ped's active weapon, for the HUD.
pub(crate) unsafe fn local_weapon_clip() -> Option<(i32, i32)> {
    local_weapon().map(|(weapon, clip, _)| (weapon, clip))
}

unsafe fn update_bloom(a: &mut Active) {
    let s = a.stats;
    let now = Instant::now();
    let dt = now.duration_since(a.last_tick).as_secs_f32().min(0.25);
    a.last_tick = now;
    if s.bloom_max <= 0.0 {
        return;
    }
    let Some((weapon, clip, speed)) = local_weapon() else {
        return;
    };
    if weapon != s.base {
        a.last_clip = -1;
        a.bloom = 0.0;
        return;
    }
    if a.last_clip >= 0 && clip < a.last_clip {
        a.bloom += s.bloom_shot * (a.last_clip - clip) as f32;
    }
    a.last_clip = clip;
    a.bloom = (a.bloom - s.bloom_recover * dt).max(0.0);
    // Walking is ~0.05-0.08 per frame unit, running/sprinting higher, jumping adds z.
    if speed > 0.04 {
        a.bloom = a.bloom.max(s.bloom_move);
    }
    a.bloom = a.bloom.min(s.bloom_max);
    for e in &a.entries {
        if e.accuracy.is_finite() && e.accuracy > 0.0 {
            wr(e.addr + WI_ACCURACY, e.accuracy / (1.0 + a.bloom));
        }
    }
}

/// Called once per frame from the Present hook (game main thread).
/// Asks the server for a fresh magazine (RPC 225, action 5) when the weapon in
/// hand holds more rounds than the active variant's clip: it was loaded under
/// another table (the class loadout, GTA's own slot switch...). The magazine is
/// never touched here (writing the loaded rounds froze the player's input); the
/// server gives the weapon again. One request per weapon change / stats change.
static STATS_GEN: AtomicU32 = AtomicU32::new(0);
static LAST_HAND: AtomicU32 = AtomicU32::new(0);
static HAND_GEN: AtomicU32 = AtomicU32::new(0);
static ASKED: AtomicU32 = AtomicU32::new(u32::MAX);
const ACTION_FRESH_MAGAZINE: u8 = 5;

unsafe fn check_magazine(a: &Active) {
    let ped: usize = rd(LOCAL_PED);
    if ped == 0 {
        return;
    }
    let slot = rd::<i8>(ped + PED_ACTIVE_SLOT) as i32;
    if !(0..13).contains(&slot) {
        return;
    }
    let weapon = ped + PED_WEAPONS + slot as usize * WEAPON_SIZE;
    let ty: i32 = rd(weapon + WEAPON_TYPE);
    let hand = (slot as u32) << 8 | (ty as u32 & 0xFF);
    if LAST_HAND.swap(hand, Ordering::Relaxed) != hand {
        HAND_GEN.fetch_add(1, Ordering::Relaxed);
    }
    if a.stats.clip == 0 || ty != a.stats.base {
        return;
    }
    let loaded: i32 = rd(weapon + WEAPON_AMMO_IN_CLIP);
    if loaded <= a.stats.clip as i32 {
        return;
    }
    let key = STATS_GEN.load(Ordering::Relaxed).wrapping_mul(65_536) ^ HAND_GEN.load(Ordering::Relaxed);
    if ASKED.swap(key, Ordering::Relaxed) == key {
        return;
    }
    let ok = net::send_game_rpc(weapon_switch::WZ_WEAPON_CYCLE_RPC_ID, &[1, ACTION_FRESH_MAGAZINE]);
    log::write(&format!(
        "weapon_stats: weapon {} has {} loaded, clip is {}: fresh magazine asked (sent={})",
        ty, loaded, a.stats.clip, ok
    ));
}

pub(crate) fn tick() {
    apply_pending();
    let Ok(mut active) = ACTIVE.lock() else {
        return;
    };
    unsafe {
        if let Some(a) = active.as_mut() {
            check_magazine(a);
            update_bloom(a);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::parse;

    /// Same bytes custom_weapons.pwn writes for "M4 CQB" (base 31, model 356, clip 20,
    /// fire 1.3, accuracy 0.8, bloom 0.2 / 0.7 / 2.0 / 1.5), after the command byte.
    #[test]
    fn parses_server_payload() {
        let mut p = vec![31u8];
        for v in [356u16, 20, 1300, 800, 200, 700, 2000, 1500] {
            p.extend_from_slice(&v.to_le_bytes());
        }
        let s = parse(&p).unwrap().unwrap();
        assert_eq!((s.base, s.model, s.clip), (31, 356, 20));
        assert!((s.fire_rate - 1.3).abs() < 1e-6 && (s.accuracy - 0.8).abs() < 1e-6);
        assert!((s.bloom_max - 2.0).abs() < 1e-6 && (s.bloom_recover - 1.5).abs() < 1e-6);
    }

    #[test]
    fn base_zero_restores_and_short_payload_is_rejected() {
        assert!(matches!(parse(&[0]), Some(None)));
        assert!(parse(&[31, 1, 2]).is_none());
    }
}
