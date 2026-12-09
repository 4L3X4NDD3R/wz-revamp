//! Q / E through the virtual weapon slot (custom_weapons.pwn).
//!
//! The server keeps extra weapons per GTA slot (e.g. a second rifle while the M4
//! is in hand) and tells us, per slot, how many there are and the position of the
//! weapon in hand within that slot's rotation (WZ-UI command 4). SA-MP never
//! reports Q/E to the server, so the weapon cycle happens here:
//!
//! CPlayerPed::ProcessWeaponSwitch(CPad*) (gta_sa.exe 1.0 US, 0x60D850, __thiscall,
//! ret 4) reads CPad::CycleWeaponRightJustDown (0x540640, E) and
//! CPad::CycleWeaponLeftJustDown (0x540610, Q) and then moves to the next slot.
//! For the local player only, in a slot with extras: E moves forward while the
//! weapon in hand is not the slot's last one, Q backwards while it is not the first,
//! by skipping GTA's switch for that frame and asking the server (RPC
//! WZ_WEAPON_CYCLE_RPC_ID, actions 1 / 2) to rotate the weapon inside the slot. At
//! the ends GTA changes slot as usual. Entering a slot with extras, E must land on
//! its first weapon and Q on its last (so the order is always the same, both ways):
//! we predict the slot GTA is going to (the next / previous one holding a weapon)
//! and, when the weapon in it is not the right end, skip GTA's switch and ask the
//! server (actions 3 / 4) to rotate that slot out of sight and arm it itself.
//! The position comes from the server (it is the one that rotates); after a
//! request, presses wait for its answer.
//! Nothing is hooked until the server reports extras.

use crate::{log, net};
use minhook::MinHook;
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicU8, AtomicUsize, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

const PROCESS_WEAPON_SWITCH: usize = 0x60_D850;
/// push esi / push edi / mov esi,ecx / call rel32 (checked before hooking).
const PROCESS_WEAPON_SWITCH_PROLOGUE: [u8; 5] = [0x56, 0x57, 0x8B, 0xF1, 0xE8];
const PAD_CYCLE_RIGHT_JUST_DOWN: usize = 0x54_0640;
const PAD_CYCLE_LEFT_JUST_DOWN: usize = 0x54_0610;

const LOCAL_PED: usize = 0xB7_CD98;
const PED_ACTIVE_SLOT: usize = 0x718;
/// CPed::m_aWeapons[13], CWeapon is 0x1C bytes with the weapon type first.
const PED_WEAPONS: usize = 0x5A0;
const WEAPON_SIZE: usize = 0x1C;
/// Player weapon camera mode (TheCamera.m_PlayerWeaponMode.m_nMode, 0xB6F858), the
/// word ProcessWeaponSwitch itself checks: 0 when not aiming, 53 aiming a rifle over
/// the shoulder; GTA refuses to switch in 7, 8, 34, 39, 42, 51 (sniper, rocket,
/// camera...). We only step through the slot in 0 and 53 and leave the rest to GTA.
/// (It used to allow 4 and 53: 4 never shows up here, so Q/E only worked aiming.)
const CAMERA_MODE: usize = 0xB6_F858;
const CAMERA_MODES_ALLOWED: [u16; 2] = [0, 53];

pub(crate) const WZ_WEAPON_CYCLE_RPC_ID: i32 = 225;
const WZ_WEAPON_CYCLE_VERSION: u8 = 1;
const DIR_NEXT: u8 = 1;
const DIR_PREV: u8 = 2;
/// Actions 3 / 4: enter a slot from the left (E) / right (Q) (+ u8 slot).
const ACTION_ENTER_NEXT: u8 = 3;
const ACTION_ENTER_PREV: u8 = 4;
/// After a request, presses are swallowed until the server answers (command 4) or
/// this long, so a fast double press cannot run ahead of the server.
const ANSWER_TIMEOUT_MS: u64 = 700;

type ProcessWeaponSwitchFn = unsafe extern "thiscall" fn(*mut c_void, *mut c_void);
type PadJustDownFn = unsafe extern "thiscall" fn(*mut c_void) -> bool;

static EXTRAS: [AtomicU8; 13] = [
    AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0),
    AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0),
    AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0),
];
/// Position of the weapon in hand within each slot (0 = first .. extras = last).
static HAND_POS: [AtomicU8; 13] = [
    AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0),
    AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0),
    AtomicU8::new(0), AtomicU8::new(0), AtomicU8::new(0),
];
static ORIGINAL: AtomicUsize = AtomicUsize::new(0);
static WANT_HOOK: AtomicBool = AtomicBool::new(false);
static HOOK_TRIED: AtomicBool = AtomicBool::new(false);

/// Time of the request still waiting for the server's answer (0 = none).
static WAITING_SINCE_MS: AtomicU64 = AtomicU64::new(0);
/// Request to send from the Present tick: action | slot << 8 (0 = none).
static PENDING: AtomicU32 = AtomicU32::new(0);
/// Total ammo (GTA's own count) of the weapon the request is about. The server's
/// copy lags behind by the last shots not synced yet, so it would store one or two
/// rounds too many when rotating right after firing; it takes the lower of both.
static PENDING_AMMO: AtomicU32 = AtomicU32::new(0);
const WEAPON_TOTAL_AMMO: usize = 0x0C;

unsafe fn slot_ammo(ped: usize, slot: i32) -> u32 {
    std::ptr::read_unaligned((ped + PED_WEAPONS + slot as usize * WEAPON_SIZE + WEAPON_TOTAL_AMMO) as *const u32)
}

fn now_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}

/// WZ-UI command 4 payload after the command byte: 13 bytes, extras per GTA slot,
/// then (newer servers) 13 bytes, position of the weapon in hand per slot.
pub(crate) fn set_extras(data: &[u8]) {
    let mut any = false;
    for (i, slot) in EXTRAS.iter().enumerate() {
        let n = data.get(i).copied().unwrap_or(0);
        slot.store(n, Ordering::Relaxed);
        any |= n > 0;
        HAND_POS[i].store(data.get(13 + i).copied().unwrap_or(0), Ordering::Relaxed);
    }
    WAITING_SINCE_MS.store(0, Ordering::Relaxed);
    log::write(&format!(
        "weapon_switch: extras per slot {:?} hand {:?}",
        &data[..data.len().min(13)],
        data.get(13..26).unwrap_or(&[])
    ));
    if any {
        WANT_HOOK.store(true, Ordering::Relaxed);
    }
}

enum Decision {
    /// Not ours: run GTA's switch.
    Gta,
    /// Skip GTA's switch this frame (request sent or waiting for one).
    Skip,
}

fn any_extras() -> bool {
    EXTRAS.iter().any(|e| e.load(Ordering::Relaxed) > 0)
}

/// Slot GTA's Q/E would go to: the next / previous one holding a weapon (slot 0,
/// fists, always counts).
unsafe fn predict_slot(ped: usize, from: i32, dir: u8) -> i32 {
    let mut s = from;
    for _ in 0..13 {
        s = if dir == DIR_NEXT { (s + 1) % 13 } else { (s + 12) % 13 };
        let ty = std::ptr::read_unaligned((ped + PED_WEAPONS + s as usize * WEAPON_SIZE) as *const u32);
        if s == 0 || ty != 0 {
            return s;
        }
    }
    from
}

unsafe fn decide(ped: usize, pad: *mut c_void) -> Decision {
    let local: usize = std::ptr::read_unaligned(LOCAL_PED as *const usize);
    if ped == 0 || ped != local || pad.is_null() || !any_extras() {
        return Decision::Gta;
    }
    let slot = std::ptr::read_unaligned((ped + PED_ACTIVE_SLOT) as *const i8) as i32;
    if !(0..13).contains(&slot) {
        return Decision::Gta;
    }
    let extras = EXTRAS[slot as usize].load(Ordering::Relaxed) as i32;

    let right: PadJustDownFn = std::mem::transmute(PAD_CYCLE_RIGHT_JUST_DOWN);
    let left: PadJustDownFn = std::mem::transmute(PAD_CYCLE_LEFT_JUST_DOWN);
    let dir = if right(pad) {
        DIR_NEXT
    } else if left(pad) {
        DIR_PREV
    } else {
        return Decision::Gta;
    };

    let mode = std::ptr::read_unaligned(CAMERA_MODE as *const u16);
    let pos = (HAND_POS[slot as usize].load(Ordering::Relaxed) as i32).min(extras);
    let note = |what: &str| {
        log::write(&format!(
            "weapon_switch: {} slot {} extras {} pos {} camera {} -> {}",
            if dir == DIR_NEXT { "E" } else { "Q" }, slot, extras, pos, mode, what
        ))
    };
    if !CAMERA_MODES_ALLOWED.contains(&mode) {
        note("GTA (camera)");
        return Decision::Gta;
    }
    let now = now_ms();
    let waiting = WAITING_SINCE_MS.load(Ordering::Relaxed);
    if waiting != 0 && now.saturating_sub(waiting) < ANSWER_TIMEOUT_MS {
        note("swallowed (waiting for the server)");
        return Decision::Skip;
    }
    let at_end = extras == 0 || if dir == DIR_NEXT { pos >= extras } else { pos <= 0 };
    if at_end {
        // Leaving this slot: if the slot GTA goes to has extras and the weapon in it
        // is not the end we enter by, let the server prepare and arm it.
        let target = predict_slot(ped, slot, dir);
        let t_extras = if target != slot { EXTRAS[target as usize].load(Ordering::Relaxed) as i32 } else { 0 };
        if t_extras > 0 {
            let want = if dir == DIR_NEXT { 0 } else { t_extras };
            let have = (HAND_POS[target as usize].load(Ordering::Relaxed) as i32).min(t_extras);
            if have != want {
                note(&format!("enter slot {} at {} (has {}) via server", target, want, have));
                let action = if dir == DIR_NEXT { ACTION_ENTER_NEXT } else { ACTION_ENTER_PREV };
                WAITING_SINCE_MS.store(now, Ordering::Relaxed);
                PENDING_AMMO.store(slot_ammo(ped, target), Ordering::Relaxed);
                PENDING.store(action as u32 | (target as u32) << 8, Ordering::Relaxed);
                return Decision::Skip;
            }
        }
        if extras > 0 {
            note("GTA (leave slot)");
        }
        return Decision::Gta;
    }
    note("rotate in slot");
    WAITING_SINCE_MS.store(now, Ordering::Relaxed);
    PENDING_AMMO.store(slot_ammo(ped, slot), Ordering::Relaxed);
    PENDING.store(dir as u32, Ordering::Relaxed);
    Decision::Skip
}

unsafe extern "thiscall" fn process_weapon_switch_detour(ped: *mut c_void, pad: *mut c_void) {
    if let Decision::Skip = decide(ped as usize, pad) {
        return;
    }
    let original = ORIGINAL.load(Ordering::Relaxed);
    if original != 0 {
        let f: ProcessWeaponSwitchFn = std::mem::transmute(original);
        f(ped, pad);
    }
}

unsafe fn install_hook() {
    let target = PROCESS_WEAPON_SWITCH as *mut c_void;
    let head = std::slice::from_raw_parts(target as *const u8, PROCESS_WEAPON_SWITCH_PROLOGUE.len());
    if head != PROCESS_WEAPON_SWITCH_PROLOGUE {
        log::write(&format!(
            "weapon_switch: unexpected bytes at {:#x} ({:02x?}), not hooking",
            PROCESS_WEAPON_SWITCH, head
        ));
        return;
    }
    let trampoline = match MinHook::create_hook(target, process_weapon_switch_detour as *mut c_void) {
        Ok(t) => t,
        Err(e) => {
            log::write(&format!("weapon_switch: create_hook failed {:?}", e));
            return;
        }
    };
    ORIGINAL.store(trampoline as usize, Ordering::Relaxed);
    if let Err(e) = MinHook::enable_hook(target) {
        log::write(&format!("weapon_switch: enable_hook failed {:?}", e));
        ORIGINAL.store(0, Ordering::Relaxed);
        return;
    }
    log::write("weapon_switch: ProcessWeaponSwitch hook installed");
}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    if WANT_HOOK.load(Ordering::Relaxed) && !HOOK_TRIED.swap(true, Ordering::Relaxed) {
        unsafe { install_hook() };
    }
    let req = PENDING.swap(0, Ordering::Relaxed);
    if req != 0 {
        let action = (req & 0xFF) as u8;
        let mut payload = vec![WZ_WEAPON_CYCLE_VERSION, action];
        if action >= ACTION_ENTER_NEXT {
            payload.push((req >> 8 & 0xFF) as u8);
        }
        // Optional trailer (older servers ignore it): u32 ammo, little endian.
        payload.extend_from_slice(&PENDING_AMMO.load(Ordering::Relaxed).to_le_bytes());
        let ok = unsafe { net::send_game_rpc(WZ_WEAPON_CYCLE_RPC_ID, &payload) };
        if !ok {
            WAITING_SINCE_MS.store(0, Ordering::Relaxed);
            log::write("weapon_switch: cycle request not sent");
        }
    }
}
