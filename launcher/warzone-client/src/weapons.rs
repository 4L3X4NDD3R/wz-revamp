//! Custom weapon models (server-driven).
//!
//! A custom weapon is a normal GTA weapon underneath (the server, sync and
//! open.mp keep seeing e.g. the M4, id 31) with a different model on top. The
//! custom model is a SA-MP custom object (AddSimpleModel, downloaded by 0.3.DL
//! like the clan skins) that the server attaches to the hand of whoever holds
//! that weapon. This module only removes GTA's own held-weapon model so the two
//! do not overlap.
//!
//! The server sends the list of weapon model ids to hide (WZ-UI command 2). Until
//! it does, nothing is hooked and the game behaves exactly as before.
//!
//! How: CPed::AddWeaponModel(int modelIndex) (gta_sa.exe 1.0 US, 0x5E5ED0,
//! __thiscall) creates the clump a ped holds and stores it in the ped at +0x4F4
//! (and the "gunflash" frame at +0x4F8). The detour always lets GTA create it:
//! skipping it made GTA treat the weapon as not ready (no two-handed hold, running
//! like unarmed). For a hidden model it then clears the render flag of every atomic
//! in that clump except the muzzle flash, so the game logic is untouched and only
//! the drawing goes away. Weapon pickups and attached objects are separate objects,
//! so a model like 356 still shows there.

use crate::log;
use minhook::MinHook;
use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicUsize, Ordering};

/// CPed::AddWeaponModel in gta_sa.exe 1.0 US.
const ADD_WEAPON_MODEL: usize = 0x5E_5ED0;
/// First bytes of that function in 1.0 US (sub esp,0Ch / push ebp / mov ebp,[esp+14h]
/// / cmp ebp,-1). Checked before hooking so another exe version is left alone.
const ADD_WEAPON_MODEL_PROLOGUE: [u8; 11] =
    [0x83, 0xEC, 0x0C, 0x55, 0x8B, 0x6C, 0x24, 0x14, 0x83, 0xFD, 0xFF];

pub(crate) const MAX_HIDDEN: usize = 8;
const PARACHUTE_WEAPON_MODEL: i32 = 371;

// CPed fields written by AddWeaponModel (see the disassembly at 0x5E5F22 / 0x5E5F38).
const PED_WEAPON_CLUMP: usize = 0x4F4;
const PED_GUNFLASH_FRAME: usize = 0x4F8;
// RenderWare 3.6: RpClump.atomicList at +0x08; RpAtomic.inClumpLink at +0x40,
// RpAtomic.clump at +0x3C, RwObject.flags at +0x02, RwObject.parent (frame) at +0x04.
const CLUMP_ATOMIC_LIST: usize = 0x08;
const ATOMIC_IN_CLUMP_LINK: usize = 0x40;
const ATOMIC_CLUMP: usize = 0x3C;
const OBJECT_FLAGS: usize = 0x02;
const OBJECT_PARENT: usize = 0x04;
const RP_ATOMIC_RENDER: u8 = 0x04;

type AddWeaponModelFn = unsafe extern "thiscall" fn(*mut c_void, i32);

static HIDDEN: [AtomicI32; MAX_HIDDEN] = [
    AtomicI32::new(-1), AtomicI32::new(-1), AtomicI32::new(-1), AtomicI32::new(-1),
    AtomicI32::new(-1), AtomicI32::new(-1), AtomicI32::new(-1), AtomicI32::new(-1),
];
static ORIGINAL: AtomicUsize = AtomicUsize::new(0);
/// Set by the RPC handler; the hook is installed from the main-thread tick.
static WANT_HOOK: AtomicBool = AtomicBool::new(false);
static HOOK_TRIED: AtomicBool = AtomicBool::new(false);

fn is_hidden(model: i32) -> bool {
    model >= 0 && HIDDEN.iter().any(|h| h.load(Ordering::Relaxed) == model)
}

static LOGGED_HIDE: AtomicBool = AtomicBool::new(false);

/// Stops drawing the weapon clump GTA just created, keeping the muzzle flash.
/// Every atomic is checked to really belong to the clump before it is touched.
unsafe fn hide_weapon_clump(ped: usize) {
    let clump = *((ped + PED_WEAPON_CLUMP) as *const usize);
    if clump == 0 {
        return;
    }
    let gunflash = *((ped + PED_GUNFLASH_FRAME) as *const usize);
    let head = clump + CLUMP_ATOMIC_LIST;
    let mut link = *(head as *const usize);
    let (mut hidden, mut kept) = (0, 0);
    for _ in 0..32 {
        if link == 0 || link == head {
            break;
        }
        let atomic = link - ATOMIC_IN_CLUMP_LINK;
        if *((atomic + ATOMIC_CLUMP) as *const usize) != clump {
            log::write("weapons: clump layout mismatch, not hiding");
            return;
        }
        if gunflash != 0 && *((atomic + OBJECT_PARENT) as *const usize) == gunflash {
            kept += 1;
        } else {
            *((atomic + OBJECT_FLAGS) as *mut u8) &= !RP_ATOMIC_RENDER;
            hidden += 1;
        }
        link = *(link as *const usize);
    }
    if !LOGGED_HIDE.swap(true, Ordering::Relaxed) {
        log::write(&format!(
            "weapons: first hide on ped {:#x}: {} atomics hidden, {} muzzle flash kept",
            ped, hidden, kept
        ));
    }
}

unsafe extern "thiscall" fn add_weapon_model_detour(ped: *mut c_void, model: i32) {
    let original = ORIGINAL.load(Ordering::Relaxed);
    if original == 0 {
        return;
    }
    let f: AddWeaponModelFn = std::mem::transmute(original);
    f(ped, model);
    // 371 is the parachute weapon's model (the backpack): hidden only on peds wearing a
    // skin with a custom clan parachute (parachute.rs).
    if !ped.is_null() && (is_hidden(model) || (model == PARACHUTE_WEAPON_MODEL && crate::parachute::ped_listed(ped as usize))) {
        hide_weapon_clump(ped as usize);
    }
}

/// Asks for the AddWeaponModel hook (parachute.rs needs it without a hidden list).
pub(crate) fn want_hook() {
    WANT_HOOK.store(true, Ordering::Relaxed);
}

/// Replaces the hidden list (called from the WZ-UI RPC handler).
pub(crate) fn set_hidden(models: &[i32]) {
    for (i, slot) in HIDDEN.iter().enumerate() {
        slot.store(models.get(i).copied().unwrap_or(-1), Ordering::Relaxed);
    }
    log::write(&format!("weapons: hidden held models {:?}", models));
    if !models.is_empty() {
        WANT_HOOK.store(true, Ordering::Relaxed);
    }
}

unsafe fn install_hook() {
    let target = ADD_WEAPON_MODEL as *mut c_void;
    let head = std::slice::from_raw_parts(target as *const u8, ADD_WEAPON_MODEL_PROLOGUE.len());
    if head != ADD_WEAPON_MODEL_PROLOGUE {
        log::write(&format!(
            "weapons: unexpected bytes at {:#x} ({:02x?}), not hooking (gta_sa.exe is not 1.0 US?)",
            ADD_WEAPON_MODEL, head
        ));
        return;
    }
    let trampoline = match MinHook::create_hook(target, add_weapon_model_detour as *mut c_void) {
        Ok(t) => t,
        Err(e) => {
            log::write(&format!("weapons: create_hook failed {:?}", e));
            return;
        }
    };
    ORIGINAL.store(trampoline as usize, Ordering::Relaxed);
    if let Err(e) = MinHook::enable_hook(target) {
        log::write(&format!("weapons: enable_hook failed {:?}", e));
        ORIGINAL.store(0, Ordering::Relaxed);
        return;
    }
    log::write("weapons: AddWeaponModel hook installed");
}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    if WANT_HOOK.load(Ordering::Relaxed) && !HOOK_TRIED.swap(true, Ordering::Relaxed) {
        unsafe { install_hook() };
    }
}
